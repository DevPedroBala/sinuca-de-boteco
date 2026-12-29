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
- Posicionar: apontar direito = lugar; analogico direito = girar; analogico esquerdo = altura;
  X = tamanho; Y = escanear o quarto; gatilho direito = confirmar.
- Jogar: segure o GRIP direito para pegar o taco (solto, ele fica na borda direita da mesa).
- Apoio: leve a mao esquerda ate o taco e segure o GRIP esquerdo. Gatilho direito trava a mira.
- B = arrumar as bolas; Y = reposicionar; MENU = baixar atualizacao.

## Atualizacao
Cada alteracao enviada ao GitHub gera uma versao nova. O jogo avisa; aperte MENU e confirme.
(A instalacao de dentro do jogo ainda precisa ser testada no Quest.)

## Aviso
A chave em `android_key/` fica publica no repositorio. Serve para testes; antes de distribuir o jogo,
troque por uma chave secreta.

Luvas: modelo CC0 do projeto Godot XR Tools (ver assets/hand/License.md).
