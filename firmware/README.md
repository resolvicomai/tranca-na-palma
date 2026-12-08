# Programa da telinha

A tela mostra **SEM RITMO** quando a placa ainda precisa aprender. O app do Mac manda começar o treino. O microfone da placa detecta três palmas e mede as duas pausas entre elas. Quando você repete o ritmo, a tela mostra **ACERTOU** e a placa avisa o Mac pelo cabo.

## Placa compatível

LCDWIKI **ES3C28P**, com tela capacitiva de 2,8 polegadas, chip ESP32-S3 e 16 MB de flash. A letra **C** distingue esse modelo da variante ES3N28P. As fotos da frente e do verso, o código do modelo e os pinos estão na [ficha do fabricante](https://www.lcdwiki.com/2.8inch_ESP32-S3_Display).

## Arquivo para instalar

[Baixar a imagem unificada](../docs/downloads/tranca-na-palma.bin). Tamanho de 301.712 bytes. A imagem começa em `0x0` e inclui a inicialização, a tabela de partições e o aplicativo. A gravação substitui o programa anterior e limpa o ritmo salvo. O [instalador](https://resolvicomai.github.io/tranca-na-palma/instalar/) orienta a guardar uma cópia integral da placa primeiro.

SHA-256 da imagem distribuída:

```text
b41186732cf4cb88d79981d0a3641ce8b2aa2cca8e04b66455fef87ad64f9e4e
```

## Como compilar

Use o [ESP-IDF v5.4.2 da Espressif](https://github.com/espressif/esp-idf/tree/v5.4.2). Com o ambiente dessa versão ativo, entre na pasta `firmware` do projeto e rode:

```sh
idf.py -DIDF_TARGET=esp32s3 build
cd build
esptool.py --chip esp32s3 merge_bin -o tranca-na-palma.bin @flash_args
```

O arquivo de saída fica em `firmware/build/tranca-na-palma.bin`. O esptool usado para montar a imagem distribuída foi a versão 4.9.0 que acompanha esse ambiente. A data da compilação entra na imagem. Por isso, uma nova compilação pode produzir outro SHA-256.

## Como o reconhecimento funciona

- [main.c](main/main.c) lê o microfone a 16 kHz, guarda o ritmo na placa e conversa com o Mac pelo USB.
- [recognition.c](main/recognition.c) procura picos curtos de som. Compara as duas pausas e o andamento da sequência. Cada pausa pode durar de 0,16 a 1,7 segundo.
- [screen.c](main/screen.c) desenha os avisos na tela. O projeto usa o microfone embutido e o canal esquerdo do conversor ES8311.
- A placa guarda as duas pausas e uma referência de volume. As amostras de áudio são descartadas depois da análise. O USB transporta comandos e eventos como `CLAP` e `MATCH`. O identificador da placa segue pelo cabo para que o app reconheça a mesma unidade quando você a conectar de novo.

Estalos, uma batida na mesa e alguns sons da fala também podem disparar o detector. Experimente no modo de teste enquanto fala, na distância em que pretende usar.

## O que foi conferido

Uma ES3C28P recebeu a imagem pela ferramenta oficial da Espressif. Depois de reiniciar, o código lido de volta coincidiu com a imagem distribuída. Só a região que guarda configurações mudou. A placa respondeu pelo USB e emitiu eventos de palma. Em 7 de dezembro de 2026, com essa imagem e a versão anterior do app do Mac, ela aprendeu um ritmo de três estalos de dedo, recusou um ritmo diferente e fez o Mac bloquear a tela quando o certo se repetiu. O treino com a pessoa falando ainda precisa de teste na bancada.

## Componentes de terceiros

Os créditos, as versões e as licenças estão nos [avisos do firmware](TERCEIROS.md).
