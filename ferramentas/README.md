# Se o navegador perder a conexão com a placa

Este caminho usa o **esptool 5.7.0**, a ferramenta oficial da Espressif. Ele salva uma cópia completa de 16 MiB, reabre o arquivo e confere com a placa antes de gravar. Você precisa de uma **LCDWIKI ES3C28P**, um cabo USB de dados e Python 3.10 ou mais recente no Mac.

## Preparar o Mac

1. [Baixe o projeto em ZIP](https://github.com/resolvicomai/tranca-na-palma/archive/refs/heads/main.zip) e dê dois cliques para descompactar.
2. Abra o Terminal. Digite `cd`, dê um espaço, arraste a **pasta descompactada** do Finder para o Terminal e aperte Return.
3. Cole estas linhas. Elas preparam o esptool dentro dessa pasta.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install 'esptool==5.7.0'
```

Se o Mac disser que não encontrou uma versão compatível de Python, use o [instalador oficial para macOS](https://www.python.org/downloads/macos/) e repita o passo 3. [Instruções da Espressif](https://docs.espressif.com/projects/esptool/en/latest/esp32s3/installation.html).

## Ligar e gravar

Feche a aba do gravador e encerre o app das palmas, se estiver aberto. Conecte **uma** telinha pelo cabo. Rode:

```sh
.venv/bin/python ferramentas/instalar.py
```

Confira o código do modelo na placa ou na embalagem e digite quando o Terminal pedir. Se ele aceitar, começa a leitura. A cópia fica na sua pasta de usuário, em **Tranca na Palma → Copias**. Guarde esse arquivo com o nome que o programa lhe deu. Ele contém o estado anterior da sua placa e pode incluir dados seus. Ao filmar, deixe fora do quadro o nome da cópia e qualquer caminho pessoal que apareça no Terminal.

Espere aparecer **Programa instalado e conferido**. Abra o [app para Mac](../docs/downloads/Tranca-na-Palma-macOS.zip) e comece pelo modo de teste.

## Se a gravação parou

Se o erro apareceu **antes** de guardar a cópia, reconecte a telinha, feche os apps que usam o USB e rode o comando de instalação outra vez. Se o erro apareceu **depois** de guardar a cópia, volte à mesma pasta no Terminal. Digite o comando abaixo, dê um espaço, arraste o arquivo `original-…bin` do Finder para o Terminal e aperte Return.

```sh
.venv/bin/python ferramentas/instalar.py --retomar
```

O programa confere a identidade da placa, o conteúdo da cópia e a área da memória que a instalação deixa intacta. Você mantém o mesmo arquivo para voltar ao estado anterior.

## Para devolver o programa anterior

Digite a linha abaixo, dê um espaço e arraste para o Terminal a cópia guardada **antes da primeira gravação** desta placa. Aperte Return e confirme quando o programa pedir. Essa operação restaura os 16 MiB e substitui o ritmo aprendido.

```sh
.venv/bin/python ferramentas/instalar.py --restaurar
```

O final esperado é **Programa anterior restaurado e conferido**. O projeto usa [a API oficial do esptool](https://docs.espressif.com/projects/esptool/en/latest/esp32s3/esptool/scripting.html) e mantém a mesma conexão a 115200 durante a leitura, a gravação e a conferência.
