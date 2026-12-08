# Tranca na Palma

Invente um ritmo de três palmas. Uma telinha ESP32 aprende as pausas e avisa o Mac pelo cabo quando você repete. Você pode ensaiar com a tela aberta e ativar o bloqueio quando quiser.

[**Experimentar o ritmo no navegador**](https://resolvicomai.github.io/tranca-na-palma/) · [**Instalar na placa**](https://resolvicomai.github.io/tranca-na-palma/instalar/) · [**Baixar o app para Mac**](https://resolvicomai.github.io/tranca-na-palma/downloads/Tranca-na-Palma-macOS.zip)

[![Simulador do Tranca na Palma mostrando três batidas com pausas diferentes](docs/assets/capa.png)](https://resolvicomai.github.io/tranca-na-palma/)

## Pra fazer na bancada

- **Telinha LCDWIKI ES3C28P** de 2,8 polegadas, com toque, microfone e 16 MB de memória. Confira a letra **C** no modelo. A página tem um desenho que você pode girar e comparar com as [fotos do fabricante](https://www.lcdwiki.com/2.8inch_ESP32-S3_Display).
- **Cabo USB-C de dados** e um Mac com macOS 14 ou mais recente. O cabo alimenta a placa e leva o sinal até o app. A montagem dispensa solda.
- **Chrome no computador** para usar o gravador da página. Se o navegador perder a conexão, siga o [passo a passo com o esptool oficial](ferramentas/README.md).

## Do primeiro toque ao bloqueio

1. **Experimente no site.** Use o botão **Bater palma** pra criar um ritmo no simulador. Ouça as pausas e tente repetir. Esse ensaio funciona até no celular, sem placa e sem acesso ao microfone.
2. **Prepare a placa.** O instalador lê os 16 MiB de memória, confere o conteúdo e pede pra guardar uma cópia no seu computador antes da gravação. Mantenha o arquivo com o nome sugerido. Para voltar ao que tinha antes, use a opção de restaurar a cópia da própria placa.
3. **Ensine seu ritmo.** Feche o gravador. No app do Mac, clique em **Ensinar meu ritmo** e bata três palmas de verdade. Experimente no modo de teste enquanto conversa. A telinha mostra **ACERTOU** quando reconhece a sequência.
4. **Ative o bloqueio.** Crie o atalho com a ação **Bloquear Tela**, dê a ele o nome indicado no app e ative o bloqueio. O Mac continua usando a senha ou o Touch ID de sempre pra desbloquear. [Como configurar o app e o atalho](macos/README.md)

## Como as peças conversam

| Onde | O que acontece | Onde olhar no código |
| --- | --- | --- |
| Telinha | O microfone capta o som. O programa detecta as batidas, aprende os intervalos e compara o próximo ritmo. | [Firmware e compilação](firmware/README.md) |
| Cabo USB | A telinha envia eventos de palma e reconhecimento. O áudio fica na placa e as amostras são descartadas. | [Protocolo no firmware](firmware/main/main.c) |
| Mac | O app reconhece a telinha, mostra os acertos e chama o atalho quando o bloqueio está ativo. | [Aplicativo em Swift](macos/) |
| Navegador | O simulador compara os toques no botão. O gravador conversa com a porta USB escolhida e salva a cópia no computador. | [Simulador](docs/assets/ritmo.js) · [Gravador](docs/instalar/) |

## O que já foi testado

O bloqueio funcionou de ponta a ponta em 7 de dezembro de 2026, com **estalos de dedo**. A placa aprendeu um ritmo de três estalos e recusou um ritmo diferente. Quando o certo se repetiu, ela mostrou **ACERTOU** e o Mac bloqueou a tela. A imagem na placa era a mesma que está aqui pra baixar. No Mac rodava a versão anterior do app, que se chamava Palmas na bancada.

A ferramenta da Espressif gravou a imagem em uma ES3C28P real. A cópia de segurança foi conferida contra a memória. Depois de reiniciar, a placa respondeu pelo USB e emitiu eventos de palma. O código lido de volta bateu com a imagem distribuída.

O app que está aqui pra baixar foi testado com portas simuladas. A instalação e a restauração pelo navegador, também. Falta ensaiar esses três com a placa ligada, e falta o treino com alguém falando. Estalos e batidas na mesa podem se parecer com palmas.

## Arquivos e créditos

Os downloads públicos são o [programa que vai na placa](docs/downloads/tranca-na-palma.bin) e o [app do Mac](docs/downloads/Tranca-na-Palma-macOS.zip). Os [resumos SHA-256](docs/downloads/SHA256SUMS.txt) permitem conferir se uma cópia baixou inteira. O backup de cada placa pertence à pessoa que o salvou e pode conter configurações particulares. Guarde-o fora do repositório.

Os componentes de terceiros têm avisos próprios. [Firmware](firmware/TERCEIROS.md) · [Gravador USB](docs/instalar/vendor/creditos.txt) · [Archivo Black](docs/assets/ArchivoBlack-OFL.txt) · [Barlow](docs/assets/Barlow-OFL.txt).

## Licença

O código do projeto está sob a [licença MIT](LICENSE). Você pode usar, mudar e distribuir, desde que o aviso de autoria e o texto da licença vão junto. Os componentes de terceiros listados acima seguem as licenças deles.
