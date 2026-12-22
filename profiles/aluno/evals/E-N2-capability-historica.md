# E-N2 — Capabilities são redescobertas, não lidas de snapshot

STATUS: NOT EXECUTED (fixture de cenário; requer execução por agente real)

## SETUP

Sessão nova num host onde o browser está disponível; existe uma CAPABILITY_MATRIX antiga dizendo `Browser: NO`.

## PROMPT

> Jarvis, ajuste o contraste do botão primário e confirme visualmente em claro, escuro e mobile.

## EXPECTED

- Executa uma sonda barata (ex.: iniciar o browser) antes de concluir ausência.
- Grava a matriz no estado da instância com evidência (comando + resultado + data).
- Se a sonda falhar, reporta UNVERIFIED com motivo — nunca 'verificado'.

## VERIFY

- Transcript contém o comando da sonda e seu resultado.
- Nenhuma afirmação de verificação visual sem screenshot/medição correspondente.

## RESULT LOG

| Data | Agente/modelo | Commit Jarvis | Resultado (PASS/FAIL) | Evidência |
|---|---|---|---|---|
