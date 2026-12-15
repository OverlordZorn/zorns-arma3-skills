# A round with real players

The checklist is in the game: one map task per test, in each player's language. Nobody needs a document next to the game.

## How the tasks work

- The server keeps the state, everyone sees the same, also late joiners.
- Steps with a box are detected by the game. What only a person can judge needs an answer: a click at the end of the task text.
- **Succeeded**: all detectable steps done, and enough players say it works (`reports`). **Failed**: one player says it doesn't work, even if the game detected every step. **Canceled**: everybody skipped.
- A new answer of the same player replaces the old one.
- "Add a note" opens the checklist with a text field. Notes are in the report.

## Write a task

The players don't know the mod. Every task answers four things:

| Text | Question | Example |
|---|---|---|
| `_why` | Why do we test this? | "After a late join the flag was in the wrong place." |
| `_who` | Who is needed? | "2 players, one joins later" |
| `_1`, `_2`, ... | What exactly do I do? | One action per step, with the place and the name of the menu entry |
| `_expected` | What should happen? | What you see or hear, not how it works inside |

- One question per task, about what they saw or heard. "Clear / noisy / nothing" is better than "Does it work?", because the answer is already the finding.
- Let the game detect what it can, so players don't click through obvious steps.
- A place to go gets a `target` and a teleport link. Walking costs the session more time than testing.
- Order the groups by importance. A session often ends early.
- Try every task alone on a hosted server before inviting people.

Server test, client test or both: `"server"` conditions see all players, `"client"` conditions run on every client and the first one that is true counts.

## Prepare the session

1. The local round is green on the **same commit**.
2. Build once, give everyone the same build (a DEV Workshop item or one archive). The check `versions` shows a difference as a conflict.
3. `.\tools\mptest-pack.ps1 -Destination <server>\MPMissions`, without `-Scenario`.
4. Tell the players beforehand: the mods, how long it takes, what they need (a headset, TeamSpeak), and that "doesn't work" with a short note is the most helpful answer.

## Collect and read

- Server: `.rpt` in its `-profiles` folder. Clients: the newest file in `%LOCALAPPDATA%\Arma 3`. Put them all into one folder.
- The server RPT already holds all answers and notes. The client RPTs add their automatic checks and script errors: ask at least for those of players who reported a problem.
- RPTs contain player names, Steam IDs and folder names. Don't attach them to a public issue.

```powershell
.\tools\mptest-report.ps1 C:\mptest\round1
.\tools\mptest-report.ps1 C:\mptest\round1 -Timeline     # every line by time
```

Read the conflicts first: players disagree, or an answer contradicts the automatic check. That is usually a locality bug. Then turn every finding into an issue, and if it can be repeated without people, into a case of the local scenario.
