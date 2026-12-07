# Tranca na Palma no Mac

O microfone fica na telinha. O app recebe os sinais pelo cabo USB e mostra quando a placa reconhece suas três palmas. O som fica na placa. O app guarda no Mac a placa escolhida e sua preferência de bloqueio.

## Abrir pela primeira vez

1. [Baixe o app](https://resolvicomai.github.io/tranca-na-palma/downloads/Tranca-na-Palma-macOS.zip), abra o ZIP e arraste **Tranca na Palma** para **Aplicativos**. Requer macOS 14 ou posterior, em Mac Intel ou com chip da Apple.
2. Abra o app. A primeira vez começa em **Modo de teste**. O pacote tem assinatura local e não tem notarização da Apple. Se o macOS bloquear a abertura, confira se o arquivo veio deste projeto. Para autorizar só este app, siga o procedimento da Apple em **Ajustes do Sistema → Privacidade e Segurança**. [Orientação da Apple](https://support.apple.com/pt-br/102445)
3. Feche o gravador e conecte pelo cabo de dados só a telinha ES3C28P com o programa das palmas. Espere aparecer **Placa conectada**. Se outro app das palmas estiver aberto, libere o USB nele ou encerre esse app.
4. Clique em **Ensinar meu ritmo**. Faça três palmas com duas pausas fáceis de repetir. Deixe de 0,2 a 1,5 segundo entre uma palma e outra. Quando aparecer **Ritmo guardado**, espere um instante e repita. **Acertou!** confirma o ritmo, com o Mac ainda aberto.
5. Fale por meio minuto, como se estivesse gravando. Confira se aparece algum acerto só com a voz. Depois tente um ritmo diferente e, por último, o ritmo que você ensinou. Se precisar, ensine de novo antes de ativar.

## Usar o ritmo para trancar

1. No app **Atalhos** do Mac, clique em **+**. Na busca de ações, procure **Bloquear Tela** e adicione essa ação.
2. Dê ao atalho o nome exato **Trancar e apagar a tela (Mac)**. Mantenha só um atalho com esse nome. Confira no editor que a única ação é **Bloquear Tela**. Para experimentar o efeito, salve o que estiver fazendo e clique no triângulo de execução do Atalhos. Seu Mac deve pedir o desbloqueio de sempre.
3. Volte ao **Tranca na Palma**. Clique em **Ativar bloqueio** e confirme. Com o app aberto e essa mesma placa conectada, o próximo acerto chama o atalho. O app fica na barra de menus quando você fecha a janela e volta em segundo plano nos próximos logins.
4. Para pausar, abra o ícone das palmas na barra de menus e escolha **Desativar bloqueio**. **Testar sem trancar** também desativa o bloqueio e o início automático. Se for voltar ao gravador, use **Liberar USB**.

A placa compara as pausas entre os sons. Outra pessoa pode repetir seu ritmo. O Mac usa a senha ou o Touch ID de sempre para desbloquear. O app chama o atalho salvo localmente, pelo identificador que encontrou quando você ativou o bloqueio. Se você editar o conteúdo desse atalho depois, revise as ações antes de ativar de novo.

## Compilar no Mac

Com as ferramentas de linha de comando da Apple e o SDK de macOS disponíveis, rode dentro desta pasta:

```sh
./compilar.sh
```

O script compila as versões Intel e Apple Silicon, gera o ícone, verifica a assinatura local e cria `Tranca-na-Palma-macOS.zip` na pasta atual. Ele também aceita o caminho de saída como primeiro argumento.

O app procura a interface USB Serial/JTAG da Espressif, identifica o programa pelo protocolo `PALMAS/1` e associa o bloqueio à placa escolhida. Para mudar de unidade, use **Escolher outra placa** no menu das palmas.

Para rodar o teste com duas portas USB simuladas, use `./testar.sh`. Ele confere o modo de teste, a placa escolhida, a sequência de três palmas, a repetição imediata, a desconexão e a falha de microfone. Nenhum atalho é executado nesse teste.
