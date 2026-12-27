# Zorn's Arma 3 skills

My personal skills for [Claude Code](https://claude.com/claude-code), made for my own Arma 3 mods built with [HEMTT](https://github.com/BrettMayson/HEMTT). They follow my setup and habits, so expect to adapt them. If they are useful to you, feel free to take a look.

| Skill | What it does |
|---|---|
| [`arma3-autotest`](skills/arma3-autotest/SKILL.md) | Write, run and read automated in-game tests. Uses the autotest mission and runner from [ZRN-Mod-Template](https://github.com/OverlordZorn/ZRN-Mod-Template). |
| [`arma3-models`](skills/arma3-models/SKILL.md) | Build models for Arma 3 from code: p3d, model.cfg, materials and textures, checked before the game starts. Contains a p3d reader and writer, a checker and a starter model. |
| [`arma3-mp-test`](skills/arma3-mp-test/SKILL.md) | Test in multiplayer: a local dedicated server with two clients, unattended, and rounds with players whose checklist is in the game. Uses the missions and runners from [ZRN-Mod-Template](https://github.com/OverlordZorn/ZRN-Mod-Template). |
| [`arma3-screenshots`](skills/arma3-screenshots/SKILL.md) | Take screenshots in Arma 3 with no one at the game, or record a short video of a change. Contains a template mission. |
| [`cigs-mouth-cover`](skills/cigs-mouth-cover/SKILL.md) | Find headgear that covers the mouth, for [Immersive Cigs](https://github.com/CVO-Org/immersive-cigs-rewrite). |

## Install

In Claude Code:

```
/plugin marketplace add OverlordZorn/zorns-arma3-skills
/plugin install zorns-arma3-skills@zorns-arma3-skills
```

For automatic updates, open `/plugin`, go to **Marketplaces**, select `zorns-arma3-skills` and turn auto-update on (it is off by default for third-party marketplaces). The plugin has no version number on purpose: every commit on `main` is an update.

## Changing a skill

Edit it here, not in a copy inside a mod repository. This repository is public: no private paths, names or credentials.

## License

[MIT](LICENSE)
