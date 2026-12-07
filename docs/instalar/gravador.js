(() => {
  'use strict';

  const MiB = 1024 * 1024;
  const capacity = 16 * MiB;
  const appOffset = 0x10000;
  const imageLength = 301712;
  const imageSHA = 'b41186732cf4cb88d79981d0a3641ce8b2aa2cca8e04b66455fef87ad64f9e4e';
  const sector = 4096;
  const tableEnd = 0x9000;
  const bootTableSHA = '3acf4aa9290183a1c2981e300b7afc89d5c820d09bd26e92204156382cd851e0';
  const appSectorSHA = '61250d9424e37b4079fecc24fa988616f223c445225a02fe8e0ad4abd2e2e67c';
  const untouchedOffset = Math.ceil(imageLength / sector) * sector;
  const appMD5 = '3a16754e61a7ce78206a5fe3b8a89f07';
  const get = id => document.getElementById(id);
  const available = window.isSecureContext && navigator.serial && window.showSaveFilePicker && crypto.subtle;
  const terminal = {clean() {}, write() {}, writeLine() {}};
  const message = text => { get('status').textContent = text; };
  class Notice extends Error {}

  let session;
  let candidate;
  let saved;
  let mayInstall = false;
  let recoveryOnly = false;
  let busy = false;
  let writing = false;
  let unplugged = false;

  function progress(value) {
    get('medidor').hidden = value === null;
    if (value === null) return;
    const rounded = Math.min(100, Math.round(value));
    get('barra').value = rounded;
    get('porcento').textContent = rounded + '%';
  }

  function controls() {
    const ready = Boolean(session?.id) && !unplugged;
    get('modelo').disabled = busy || ready;
    get('conectar').disabled = busy || ready || !available || !get('modelo').checked;
    get('sair').disabled = busy || !ready;
    get('ler').disabled = busy || !ready;
    get('salvar').disabled = busy || !ready || !candidate;
    get('arquivo').disabled = busy || !ready;
    get('gravar').disabled = busy || !ready || !saved || !mayInstall;
    get('recuperacao').hidden = !recoveryOnly;
    get('interrompida').disabled = busy || !ready || !recoveryOnly;
    get('restaurar').disabled = busy || !ready || !saved || (recoveryOnly && !get('interrompida').checked);
  }

  function forgetCopy() {
    candidate = saved = null;
    mayInstall = recoveryOnly = false;
    get('interrompida').checked = false;
    get('arquivo').value = '';
  }

  async function release(reset = false) {
    const connection = session;
    session = null;
    forgetCopy();
    unplugged = false;
    if (!connection) return;
    try {
      if (reset && connection.id) await connection.loader.after('hard_reset');
    } finally {
      await connection.transport.disconnect();
    }
  }

  async function quietRelease(reset = false) {
    try { await release(reset); } catch { /* A removed device is already unavailable. */ }
  }

  function action(id, event, task) {
    get(id).addEventListener(event, async () => {
      if (busy || get(id).disabled) return;
      busy = true;
      controls();
      try {
        await task();
      } catch (error) {
        if (error.name === 'NotFoundError' || error.name === 'AbortError') {
          message('Você cancelou a seleção. Pode tentar de novo.');
        } else if (error instanceof Notice) {
          message(error.message);
        } else {
          await quietRelease();
          progress(null);
          message('A comunicação parou. Feche o app das palmas, confira o cabo e escolha a porta de novo. Se já salvou a cópia, selecione esse arquivo no passo 2. O método pelo Terminal está em “A porta sumiu ou a leitura parou”.');
        }
      } finally {
        if (unplugged) {
          await quietRelease();
          progress(null);
          message('O cabo saiu. Reconecte a placa, escolha a porta de novo e use a cópia que já salvou, se houver.');
        }
        busy = false;
        controls();
      }
    });
  }

  const hex = bytes => Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
  async function sha256(bytes) { return hex(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))); }
  async function filename(bytes) { return 'original-' + session.id + '-' + await sha256(bytes) + '.bin'; }
  function words(...numbers) {
    const packet = new DataView(new ArrayBuffer(numbers.length * 4));
    numbers.forEach((num, i) => packet.setUint32(i * 4, num, true));
    return new Uint8Array(packet.buffer);
  }

  action('conectar', 'click', async () => {
    const port = await navigator.serial.requestPort({filters:[{usbVendorId:0x303a, usbProductId:0x1001}]});
    const transport = new window.PalmasSerial.Transport(port);
    const loader = new window.PalmasSerial.ESPLoader({
      transport, baudrate:115200, romBaudrate:115200, serialOptions:{bufferSize:65536}, terminal
    });
    session = {port, transport, loader};
    progress(null);
    get('continuar').hidden = true;
    message('Conferindo o chip, o tamanho da memória e as proteções da placa…');
    try {
      await loader.main();
      if (loader.chip?.CHIP_NAME !== 'ESP32-S3' || loader.secureDownloadMode || !loader.IS_STUB) {
        throw new Notice('Esta porta não corresponde a um ESP32-S3 com leitura liberada. Confira o modelo e a porta escolhida.');
      }
      const {parsedFlags, flashCryptCnt, chipId} = await loader.getSecurityInfo();
      const encrypted = Number.isInteger(flashCryptCnt) && flashCryptCnt.toString(2).replaceAll('0','').length % 2 === 1;
      if (chipId !== 9 || parsedFlags?.SECURE_BOOT_EN !== false || parsedFlags?.SECURE_DOWNLOAD_ENABLE !== false ||
          !Number.isInteger(flashCryptCnt) || flashCryptCnt < 0 || flashCryptCnt > 7 || encrypted) {
        throw new Notice('A proteção do chip está ativa ou não pôde ser identificada. A gravação ficou bloqueada.');
      }
      if (await loader.detectFlashSize() !== '16MB') {
        throw new Notice('O tamanho da memória é diferente de 16 MiB. Confira se escolheu a ES3C28P.');
      }
      const address = String(await loader.chip.readMac(loader)).toLowerCase().replaceAll(':', '');
      if (!/^[0-9a-f]{12}$/.test(address) || /^(?:0{12}|f{12})$/.test(address)) {
        throw new Notice('A placa não respondeu com uma identificação válida. Reconecte e tente de novo.');
      }
      session.id = address;
      message('Placa reconhecida. Clique em Ler a placa ou selecione a cópia que você já guardou.');
    } catch (error) {
      await quietRelease();
      throw error;
    }
  });

  async function checksum(address, size) {
    return String(await session.loader.flashMd5sum(address, size)).toLowerCase();
  }

  async function validImage(bytes, start, end) {
    if (end - start < 24 || bytes[start] !== 0xe9 || bytes[start + 12] !== 9 || bytes[start + 13] !== 0) return false;
    const segments = bytes[start + 1];
    if (segments < 1 || segments > 16 || bytes[start + 23] > 1) return false;
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    let pos = start + 24;
    let xor = 0xef;
    for (let n = 0; n < segments; n++) {
      if (pos + 8 > end) return false;
      const size = view.getUint32(pos + 4, true);
      pos += 8;
      if (size % 4 !== 0 || size > end - pos) return false;
      const next = pos + size;
      while (pos < next) xor ^= bytes[pos++];
    }
    // ESP image checksum is the last byte of its 16-byte aligned footer.
    const footerEnd = start + 16 * (Math.floor((pos - start) / 16) + 1);
    if (footerEnd > end || bytes[footerEnd - 1] !== xor) return false;
    if (!bytes[start + 23]) return true;
    return footerEnd + 32 <= end && await sha256(bytes.subarray(start, footerEnd)) === hex(bytes.subarray(footerEnd, footerEnd + 32));
  }

  async function validateOriginal(bytes) {
    if (bytes.length !== capacity || !await validImage(bytes, 0, 0x8000)) {
      throw new Notice('O início da memória está incompleto. Use a cópia guardada antes de instalar.');
    }
    if (await sha256(bytes.subarray(0, tableEnd)) === bootTableSHA ||
        await sha256(bytes.subarray(appOffset, appOffset + sector)) === appSectorSHA) {
      throw new Notice('Encontrei parte do programa das palmas. Use a cópia guardada antes de instalar.');
    }
    // Each ESP-IDF partition entry is 32 bytes; check the optional table MD5
    // and require at least one complete application in its declared range.
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    let intact = false;
    for (let pos = 0x8000; pos + 32 <= tableEnd; pos += 32) {
      const magic = view.getUint16(pos, true);
      if (magic === 0xebeb) {
        if (window.md5(bytes.subarray(0x8000,pos)) !== hex(bytes.subarray(pos + 16,pos + 32))) {
          throw new Notice('A tabela que organiza a memória está incompleta. Use a cópia guardada antes de instalar.');
        }
        break;
      }
      if (magic === 0xffff) break;
      if (magic !== 0x50aa) throw new Notice('A tabela que organiza a memória ficou ilegível. Use a cópia anterior.');
      const addr = view.getUint32(pos + 4, true);
      const size = view.getUint32(pos + 8, true);
      if (bytes[pos + 2] === 0 && addr >= appOffset && size > 0 && addr + size <= capacity && !intact) {
        intact = await validImage(bytes, addr, addr + size);
      }
    }
    if (!intact) throw new Notice('A memória não contém um aplicativo íntegro. Use a cópia guardada antes de instalar.');
  }

  // READ_FLASH: request one unacknowledged 1 KiB packet at a time and
  // consume its final MD5 packet before issuing the next command.
  async function readBlock(target, start, length) {
    const {loader, transport} = session;
    const packetSize = 1024;
    const response = await loader.checkCommand('read flash', loader.ESP_READ_FLASH, words(start, length, packetSize, 1));
    if (response !== 0) throw Error('READ_FLASH');
    let received = 0;
    while (received < length) {
      const frame = await transport.read(12000);
      if (!(frame instanceof Uint8Array) || frame.length !== Math.min(packetSize, length - received)) {
        throw Error('Packet size');
      }
      target.set(frame, start + received);
      received += frame.length;
      await transport.write(words(received));
    }
    const digest = await transport.read(12000);
    if (!(digest instanceof Uint8Array) || digest.length !== 16 ||
        hex(digest) !== window.md5(target.subarray(start, start + length))) throw Error('Block digest');
  }

  action('ler', 'click', async () => {
    forgetCopy();
    progress(0);
    message('Lendo a memória da telinha. Pode levar vários minutos. Deixe esta aba aberta.');
    if (await checksum(appOffset, imageLength - appOffset) === appMD5) {
      progress(null);
      throw new Notice('O programa das palmas já está na placa. Para voltar ao programa anterior, use a cópia guardada antes da instalação.');
    }
    const bytes = new Uint8Array(capacity);
    const block = 128 * 1024;
    for (let start = 0; start < capacity; start += block) {
      await readBlock(bytes, start, block);
      progress(100 * (start + block) / capacity);
    }
    await validateOriginal(bytes);
    message('Conferindo os 16 MiB com a memória da placa…');
    if (await checksum(0, capacity) !== window.md5(bytes)) throw Error('Full backup digest');
    candidate = {bytes, name:await filename(bytes)};
    message('A leitura confere. Clique em Salvar cópia, escolha uma pasta e mantenha o nome sugerido.');
  });

  action('salvar', 'click', async () => {
    const handle = await window.showSaveFilePicker({suggestedName:candidate.name, types:[{
      description:'Cópia da placa', accept:{'application/octet-stream':['.bin']}
    }]});
    if (handle.name !== candidate.name) throw new Notice('Mantenha o nome sugerido para reconhecer a cópia desta placa depois.');
    message('Salvando e reabrindo o arquivo para conferir os dados…');
    const stream = await handle.createWritable();
    try {
      await stream.write(candidate.bytes);
      await stream.close();
    } catch (error) {
      try { await stream.abort(); } catch {}
      throw error;
    }
    const file = await handle.getFile();
    const bytes = new Uint8Array(await file.arrayBuffer());
    if (file.name !== candidate.name || bytes.length !== capacity || await filename(bytes) !== candidate.name) {
      throw new Notice('O arquivo salvo ficou diferente. Escolha outra pasta e clique em Salvar cópia de novo.');
    }
    saved = bytes;
    candidate = null;
    mayInstall = true;
    message('Cópia salva e conferida. Agora você pode clicar em Instalar na placa.');
  });

  action('arquivo', 'change', async () => {
    const file = get('arquivo').files[0];
    forgetCopy();
    if (!file) return;
    if (file.size !== capacity) throw new Notice('Escolha a cópia completa de 16 MiB.');
    message('Conferindo o arquivo e a placa conectada…');
    const bytes = new Uint8Array(await file.arrayBuffer());
    if (file.name !== await filename(bytes)) {
      throw new Notice('Esse arquivo não é uma cópia reconhecida do programa anterior desta placa. Confira a pasta e o nome original.');
    }
    await validateOriginal(bytes);
    const same = (await checksum(0, capacity)) === window.md5(bytes);
    // The clamp to a whole erase sector matters. The installer may erase
    // unused bytes at the end of the last sector that it touches.
    const tailMatches = same || (await checksum(untouchedOffset, capacity - untouchedOffset)) === window.md5(bytes.subarray(untouchedOffset));
    const alreadyInstalled = tailMatches && !same && (await checksum(appOffset, imageLength - appOffset)) === appMD5;
    saved = bytes;
    mayInstall = same || alreadyInstalled;
    recoveryOnly = !tailMatches;
    if (recoveryOnly) {
      message('Até a parte que o instalador preserva está diferente. Confira o arquivo. Se uma restauração foi interrompida, abra “Quero voltar ao programa anterior” para retomá-la.');
    } else if (mayInstall) {
      message('Cópia reconhecida. Você pode instalar o programa das palmas ou restaurar sua cópia.');
    } else {
      message('O início da placa mudou, mas o restante confere com a cópia. Para voltar a um ponto conhecido, restaure sua cópia.');
    }
  });

  async function write(bytes, restore) {
    writing = true;
    progress(0);
    message(restore ? 'Restaurando os 16 MiB. Deixe o cabo conectado…' : 'Instalando o programa. Deixe o cabo conectado…');
    try {
      await session.loader.writeFlash({
        fileArray:[{address:0,data:bytes}], eraseAll:false, compress:true,
        flashMode:'keep', flashFreq:'keep', flashSize:'keep',
        calculateMD5Hash:data=>window.md5(data),
        reportProgress:(_n,count,total)=>progress(total ? count * 100 / total : 0)
      });
      message('Conferindo na placa os dados gravados…');
      if (await checksum(0, bytes.length) !== window.md5(bytes)) throw Error('Final digest');
      await quietRelease(true);
      progress(100);
      get('continuar').hidden = restore;
      message(restore ? 'Programa anterior restaurado e conferido. Tire e recoloque o cabo.' :
        'Programa instalado e conferido. Tire e recoloque o cabo. Agora abra o app no Mac para ensinar seu ritmo.');
    } finally {
      writing = false;
    }
  }

  action('gravar', 'click', async () => {
    if (!mayInstall || !saved) return;
    message('Conferindo o programa antes de começar…');
    const response = await fetch('../downloads/tranca-na-palma.bin', {credentials:'omit', referrerPolicy:'no-referrer'});
    if (!response.ok) throw new Notice('O arquivo do programa está indisponível. Tente baixar de novo em instantes.');
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.length !== imageLength || await sha256(bytes) !== imageSHA) {
      throw new Notice('O arquivo do programa ficou diferente do publicado. A gravação foi bloqueada.');
    }
    await write(bytes, false);
  });

  action('restaurar', 'click', async () => {
    if (saved && (!recoveryOnly || get('interrompida').checked) && window.confirm('Substituir tudo na telinha pela cópia original desta placa?')) await write(saved, true);
  });
  action('sair', 'click', async () => {
    await quietRelease(true);
    progress(null);
    message('Porta liberada. Agora outro app pode usar a placa.');
  });
  get('modelo').addEventListener('change', controls);
  get('interrompida').addEventListener('change', controls);
  window.addEventListener('beforeunload', event => {
    if (writing) { event.preventDefault(); event.returnValue = ''; }
  });
  navigator.serial?.addEventListener('disconnect', async event => {
    if (!session || event.target !== session.port) return;
    unplugged = true;
    if (busy) return;
    await quietRelease();
    progress(null);
    controls();
    message('O cabo saiu. Reconecte a placa e escolha a porta de novo.');
  });
  if (!available) message('Para gravar pelo cabo, abra esta página no Google Chrome do Mac. O método pelo Terminal também está disponível na página do projeto.');
  controls();
})();
