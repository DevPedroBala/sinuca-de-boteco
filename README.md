# Sinuca de Boteco

Sinuca em realidade mista para Meta Quest (versao 1: quarto, mesa, taco, maos, bolas e fisica).

## Subir no GitHub (pelo computador)
1. Crie um repositorio PUBLICO em github.com/new com o nome `sinuca-de-boteco`.
2. Extraia o zip.
3. No repositorio, clique em "uploading an existing file" e arraste TUDO que esta DENTRO da pasta, inclusive a pasta `.github`.
4. Clique em "Commit changes".
5. Aba "Actions": espere o "Gerar APK" ficar verde. Se ficar vermelho, copie o erro e mande para o Claude.
6. Aba "Releases" (lado direito da pagina inicial): baixe o `.apk`.

Se a pasta `.github` nao subir: "Add file" > "Create new file", digite `.github/workflows/build.yml`
e cole o conteudo desse arquivo.

## Instalar no Quest (so a primeira vez)
1. Crie a conta de desenvolvedor em developers.meta.com e ligue o Modo Desenvolvedor no app Meta Horizon do celular.
2. No computador, instale o SideQuest, ligue o Quest pelo cabo USB, aceite a permissao no oculos e arraste o APK.
3. No Quest: Biblioteca > filtro "Fontes desconhecidas" > Sinuca de Boteco.

## Controles
- Posicionar: apontar direito = lugar; analogico direito = girar; analogico esquerdo = altura; gatilho direito = confirmar.
- Jogar: GRIP direito pega o taco; GRIP esquerdo perto do taco faz o apoio e a mira.
  SEGURE o gatilho direito, puxe o taco para tras e empurre.
- MENU (tres tracinhos, controle esquerdo): arrumar bolas, mover mesa, 4 tamanhos, escanear, linha guia e atualizar.

Taco: guardado nas costas (mao direita atras do ombro + grip). Soltou, volta. Analogico direito para frente/tras desliza o taco na mao, para os lados gira a mesa.
Analogico esquerdo arrasta a mesa (frente, tras e lados).

Partida contra a maquina (lisas x listradas, 8 por ultimo; matou a branca ou a 8 na hora errada, perdeu), 3 niveis. No menu da para treinar sozinho.

## Atualizacao
Cada alteracao enviada ao GitHub gera uma versao nova. O jogo avisa; abra o MENU, escolha Atualizar e confirme.
(A instalacao de dentro do jogo ainda precisa ser testada no Quest.)

## Aviso
A chave em `android_key/` fica publica no repositorio. Serve para testes; antes de distribuir o jogo,
troque por uma chave secreta.

