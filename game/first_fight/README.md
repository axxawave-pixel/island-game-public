# The first fight
One hero with a sword against one Turfhopper. Double-click `Play.bat` to play.
- **Keys:** WASD run, Space jump, Shift dodge, left click hit (3 in a row), Q lock on, Esc free mouse. A controller is set up but not tried.
- **The warning is the body:** it squats flat and groans, trembles when it stops aiming, then lands where you were. Dodge sideways, then hit it while it rests.
- **Second move (16 Dec, owner found fights too easy):** close up, or after 2 hits, it rears up tall and then kicks all the way round. Normal hits no longer stop it; only the third hit does, and then not again for 5 seconds. Back off or roll when it rears.
- **Roll:** shorter (3 m), and it carries you up a block one high. Two high stops you. The distance is a guess until Portal Knights is measured.
- **Numbers:** `data/first_fight.json`. All are guesses until the owner has played.
- **Tests:** `tests/play_first_fight.gd` plays the real scene without a window. `tools/run_hidden.ps1 -Script res://tools/shots.gd` takes pictures and measures speed on a hidden desktop.
- **Stand-ins:** hero, enemy, ground, sounds and hearts are all made in code and will be replaced.
- **Missing:** co-op, the host/own PC split from `rules/hit_authority.gd`, potions, `rules/player_life.gd`, bow and bell, shake and sound settings.
