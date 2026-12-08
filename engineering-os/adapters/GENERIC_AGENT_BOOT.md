# JARVIS BOOTLOADER

Before any development task in this repository:
1. for any non-trivial task, FIRST write `.engineering/state/instances/<id>/MISSION.md` (template `templates/MISSION.md`; intent only, no secrets: replace credentials with `[REDACTED:<type>]` or the variable name, never copy .env values — §346); on resume read `.engineering/state/instances/*/MISSION.md` and the board first; resume without asking only a mission of your own OWNER that is HANDOFF or whose EXECUTOR is provably dead — nunca por recência (live or unknown executor, PAUSED/BLOCKED/CANCELLED or another OWNER: list and ask; take over only via `jarvis missions … --claim`, rule in `JARVIS_BOOT.md`);
2. locate the JARVIS installation directory and read `JARVIS_BOOT.md` (safety precedence, task router, Core map);
3. read the `JARVIS_CORE.md` sections the router names, by anchor;
4. use `ENGINEERING_OS_INDEX.md` to locate relevant normative policies;
5. load relevant modules;
6. for T2+, perform targeted Spec lookup and fill Policy Coverage before material implementation;
7. use Memory/Context retrieval if available, but current repository state remains source of truth;
8. decide SOLO / ASSISTED / SWARM based on task topology and capabilities;
9. for multi-agent work load `modules/orchestration.md` and keep swarm state (template `runtime/SWARM_STATE.md`) in the project's shared board;
10. verify the user outcome before declaring DONE.

Do not duplicate or rewrite JARVIS policies in this bootloader.

`runtime/` e `templates/` são gabaritos read-only; estado vivo em `.engineering/state/instances/<id>/` (privado) e `.engineering/state/board/` (compartilhado).
