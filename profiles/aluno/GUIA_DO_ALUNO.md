# Guia do aluno — usando o Jarvis no seu projeto

Texto-fonte para `docs/jarvis.md` do template. Escrito para quem nunca programou.

## O que é

O Jarvis é um conjunto de regras que o Claude Code lê quando você abre o seu projeto. Ele faz o Claude trabalhar como um parceiro paciente: diz em que etapa vocês estão, faz uma pergunta de cada vez (sempre com uma sugestão), cuida das partes técnicas sozinho e **não segue em frente sem você confirmar que funcionou**. Ele também guarda o que foi feito, para você poder parar e voltar no outro dia.

Você não precisa instalar o Jarvis: ele já está dentro do seu projeto, na pasta `.engineering/jarvis/`. Não mexa nela.

## Como iniciar

1. Abra o terminal na pasta do seu projeto.
2. Digite `claude` e aperte Enter.
3. Escreva: **"Vamos começar"** (na primeira vez) ou **"Onde eu parei?"** (nas próximas).

O Claude vai dizer a etapa em que vocês estão e qual é o próximo passo.

## Uso no dia a dia

- **Responda no seu ritmo.** Se não souber a resposta, diga "não sei": ele adota a sugestão dele e segue.
- **Teste o que ele mostrar.** No fim de cada funcionalidade ele diz como testar. Depois diga "funcionou" (ou conte o que não funcionou). Só então ele passa para o próximo passo.
- **Teve uma ideia nova?** Conte. Ele anota em `docs/depois.md` e volta ao que estava fazendo. Se quiser trocar a prioridade, diga "quero fazer isso agora".
- **Vai parar?** Diga "vou parar" ou "até amanhã". Ele roda os testes, salva o trabalho no Git e escreve em `docs/progresso.md` o que foi feito, o que ficou quebrado e o que fazer depois.
- **Voltou?** Diga "onde eu parei?".
- **Publicar o site (VPS):** antes de qualquer ação ele explica o que vai fazer e o risco, e espera o seu "pode". Ele faz backup antes, confere se o site, o login e os registros (logs) estão bons depois, e volta atrás se algo falhar. Ele nunca mostra senhas na conversa.

## Dois assistentes ao mesmo tempo (opcional)

Se o seu computador tem o programa `tmux` e o `jarvis` instalado, o comando `jarvis up . --duplo` abre a tela dividida: à esquerda um Claude que planeja, à direita outro que executa. Para a maioria dos casos um só (`claude`) basta.

## Se travar

1. Diga ao Claude o que aconteceu, com as suas palavras, e cole a mensagem de erro, se houver.
2. Diga "volte para o último ponto que funcionava" para desfazer o que deu errado (o Git guarda o histórico).
3. Abra `docs/progresso.md` para ver o que está registrado como quebrado.
4. Se o Claude parecer perdido ou repetir o mesmo erro, feche (`Ctrl+C` duas vezes), abra de novo com `claude` e diga "onde eu parei?".
5. Nunca apague pastas de banco de dados, backups ou containers por conta própria: peça ao Claude, que vai conferir o backup antes.
