#!/usr/bin/env python3
"""Instala o Tranca na Palma em uma ES3C28P usando a porta USB local."""

import argparse
from hashlib import sha256
from importlib.metadata import version
import os
from pathlib import Path
import re
import struct
import sys
from tempfile import NamedTemporaryFile

try:
    from esptool import cmds
    from esptool.bin_image import LoadFirmwareImage
    from esptool.util import FatalError
    from serial import SerialException
    from serial.tools.list_ports import comports
except ImportError:
    sys.exit("Falta instalar o esptool. Siga a preparação em ferramentas/README.md.")

FLASH_SIZE = 16 * 1024 * 1024
APP_OFFSET = 0x10000
SECTOR = 4096
IMAGE = Path(__file__).resolve().parents[1] / "docs/downloads/tranca-na-palma.bin"
IMAGE_SHA = "b41186732cf4cb88d79981d0a3641ce8b2aa2cca8e04b66455fef87ad64f9e4e"
BACKUP_FOLDER = Path.home() / "Tranca na Palma" / "Copias"
USB_ID = (0x303A, 0x1001)


class Stop(Exception):
    """Uma condição impede a gravação."""


def select_port():
    ports = [port for port in comports() if (port.vid, port.pid) == USB_ID]
    if len(ports) != 1:
        raise Stop("Deixe apenas uma telinha conectada ao USB com um cabo de dados.")
    return ports[0].device


def valid_image(data):
    if data[:1] != b"\xe9" or data[12:14] != b"\x09\x00":
        return False
    try:
        img = LoadFirmwareImage("esp32s3", data)
        return (bool(img.segments) and img.checksum == img.calculate_checksum()
                and (not img.append_digest or img.stored_digest == img.calc_digest))
    except (FatalError, RuntimeError, struct.error, IndexError, ValueError, TypeError):
        return False


def validate_original(data, program):
    if len(data) != FLASH_SIZE or not valid_image(data[:0x8000]):
        raise Stop("A cópia precisa conter os 16 MiB e o programa de início da ES3C28P.")
    if data[APP_OFFSET:APP_OFFSET + SECTOR] == program[APP_OFFSET:APP_OFFSET + SECTOR]:
        raise Stop("Encontrei o programa das palmas ou uma instalação incompleta. Use a cópia anterior.")
    if data[:0x9000] == program[:0x9000]:
        raise Stop("O início da memória já contém este projeto. Recupere a cópia feita antes da instalação.")
    for pos in range(0x8000, 0x9000, 32):
        magic, kind, _, addr, size = struct.unpack_from("<HBBII", data, pos)
        if magic != 0x50AA:
            break
        if kind == 0 and size > 0 and APP_OFFSET <= addr < addr + size <= FLASH_SIZE:
            if valid_image(data[addr:addr + size]):
                return
    raise Stop("A tabela da placa não aponta para um aplicativo íntegro. Use a cópia anterior.")


def load_backup(path, unit, program):
    match = re.fullmatch(r"original-([a-f0-9]{12})-([a-f0-9]{64})\.bin", path.name)
    if not match or match[1] != unit or path.stat().st_size != FLASH_SIZE:
        raise Stop("Escolha a cópia de 16 MiB desta unidade com o nome original.")
    data = path.read_bytes()
    if sha256(data).hexdigest() != match[2]:
        raise Stop("O conteúdo da cópia diverge da assinatura no nome.")
    validate_original(data, program)
    return data


def save_backup(folder, unit, data):
    """Publica o nome definitivo somente depois de salvar toda a leitura."""
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    name = f"original-{unit}-{sha256(data).hexdigest()}.bin"
    path = folder / name
    with NamedTemporaryFile(dir=folder, suffix=".part") as temp:
        temp.write(data)
        temp.flush()
        os.fsync(temp.fileno())
        try:
            os.link(temp.name, path)
        except FileExistsError:
            pass  # Será reaberto e conferido, sem sobrescrever o arquivo existente.
        directory = os.open(folder, os.O_RDONLY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    return path


def operate(rom, args, program):
    if rom.CHIP_NAME != "ESP32-S3" or not rom.uses_usb_jtag_serial():
        raise Stop("Conecte a ES3C28P diretamente pelo USB da telinha.")
    if rom.secure_download_mode or rom.get_secure_boot_enabled() or rom.get_flash_encryption_enabled():
        raise Stop("Esta placa usa proteção de gravação ou criptografia.")
    unit = bytes(rom.read_mac()).hex()
    if len(unit) != 12 or unit in ("0" * 12, "f" * 12):
        raise Stop("Não consegui identificar esta unidade com segurança.")

    esp = cmds.run_stub(rom)
    cmds.attach_flash(esp)
    if not esp.IS_STUB or cmds.detect_flash_size(esp) != "16MB":
        raise Stop("Não consegui confirmar os 16 MB de memória desta ES3C28P.")
    # Uma desconexão encerra a sessão. Só uma nova execução pode selecionar outra porta.
    esp.WRITE_FLASH_ATTEMPTS = 1

    if args.restaurar:
        payload = load_backup(args.restaurar, unit, program)
        if input("Isso substitui toda a memória. Digite RESTAURAR para continuar: ").strip() != "RESTAURAR":
            raise Stop("Restauração cancelada.")
    else:
        current = cmds.read_flash(esp, 0, len(program))
        if current[:0x9000] == program[:0x9000] and current[APP_OFFSET:] == program[APP_OFFSET:]:
            cmds.reset_chip(esp, "hard-reset")
            print("O programa já está instalado. Abra o app no Mac para ensinar seu ritmo.")
            return

        if args.retomar:
            backup = load_backup(args.retomar, unit, program)
            # A instalação toca apenas os primeiros setores. O restante deve bater com a cópia.
            end = ((len(program) + SECTOR - 1) // SECTOR) * SECTOR
            cmds.verify_flash(esp, [(end, backup[end:])])
        else:
            known = list(args.pasta.glob(f"original-{unit}-*.bin"))
            if known:
                if len(known) != 1:
                    raise Stop("Há mais de uma cópia desta unidade. Use --retomar com a cópia anterior.")
                backup = load_backup(known[0], unit, program)
                print("Conferindo a cópia existente. Se a instalação foi interrompida, use --retomar.")
            else:
                print("Lendo os 16 MiB da placa. Deixe o cabo conectado.", flush=True)
                data = cmds.read_flash(esp, 0, FLASH_SIZE)
                validate_original(data, program)
                path = save_backup(args.pasta, unit, data)
                print("Cópia guardada na pasta indicada.")
                backup = load_backup(path, unit, program)
            cmds.verify_flash(esp, [(0, backup)])
        payload = program

    print("Gravando. Aguarde a confirmação antes de tirar o cabo.", flush=True)
    cmds.write_flash(esp, [(0, payload)])
    cmds.verify_flash(esp, [(0, payload)])
    cmds.reset_chip(esp, "hard-reset")
    print("Programa anterior restaurado e conferido." if args.restaurar else
          "Programa instalado e conferido. Abra o app no Mac para ensinar seu ritmo.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pasta", type=Path, default=BACKUP_FOLDER, help="pasta para guardar a cópia original")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--restaurar", type=Path, metavar="CÓPIA", help="devolve o programa da cópia à mesma placa")
    modes.add_argument("--retomar", type=Path, metavar="CÓPIA", help="completa uma instalação interrompida")
    args = parser.parse_args()
    if version("esptool") != "5.7.0":
        raise Stop("Use a versão 5.7.0 do esptool indicada no guia.")
    program = IMAGE.read_bytes()
    if sha256(program).hexdigest() != IMAGE_SHA:
        raise Stop("O arquivo do programa mudou. Baixe uma cópia nova do projeto.")
    port = select_port()
    if input("Confira o modelo na placa e digite o código: ").strip().upper() != "ES3C28P":
        raise Stop("Este programa é para a telinha LCDWIKI ES3C28P.")
    with cmds.connect_esp(port=port, before="usb-reset", initial_baud=115200) as rom:
        operate(rom, args, program)


if __name__ == "__main__":
    try:
        main()
    except (Stop, OSError, FatalError, SerialException, EOFError, KeyboardInterrupt) as error:
        print(f"Operação interrompida. {error}", file=sys.stderr)
        sys.exit(1)
