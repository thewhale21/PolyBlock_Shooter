# PolyBlock Shooter

A sandbox military FPS: you are one soldier in an AI-driven war, alone or with up to seven friends. Built with Godot 4.8 and GDScript.

## Play it

**[Download the installer](https://github.com/thewhale21/PolyBlock_Shooter/releases/latest/download/PolyBlock-Shooter-Setup.exe)** and
run it. It needs Windows 10 or 11 and no administrator rights. Running a newer installer updates the game and keeps your progress.

Prefer not to install? [Download the zip](https://github.com/thewhale21/PolyBlock_Shooter/releases/latest/download/PolyBlock-Shooter-Windows.zip),
unpack it and run `PolyBlock Shooter.exe`.

Windows may say it protected your PC, because the game is not signed. Choose **More info**, then **Run anyway**.

## Finding the objectives

Every objective is marked with its letter and distance, from anywhere on the map. One that is behind you or off the screen waits
at the edge with an arrow. Fainter ones cannot be taken yet. On squad missions each kind of target has its own mark: somebody to
kill, somebody to free, something to blow up, papers to take, a place to hold and the way out. Before you deploy, the map shows all of them and who holds each.
You can come in at any objective your side holds, even one under attack.

## Play with friends

Pick a level in the campaign, or set up a single battle, and choose **Play with friends**. A lobby opens and waits: give your
friends the address it shows, and start when everybody is ready. Nothing else has to be installed. Up to eight
people, on the same side or against each other, with the AI filling every other place. The campaign and squad missions can be
played together too.

For a server that keeps running without the game open, install
[PolyBlock Server](https://github.com/thewhale21/PolyBlock_Shooter/releases/latest/download/PolyBlock-Server-Setup.exe) on any
Windows PC. It goes through a list of maps and modes by itself, and you change that list, the rules and the AI in your web
browser while it runs. [docs/SERVER.md](docs/SERVER.md) explains both, and how to play over the internet.

## Run it from the source

Download or clone this repository and double-click `PLAY.bat`. If Godot is not installed, it is fetched into this folder the
first time. To edit the game, open `project.godot` in Godot.

`CHECK.bat` tests every map, mode and vehicle and prints a pass/fail report. It then opens a window for about a
minute and saves pictures of every map to `logs\shots`, with frame rates in `logs\photos.txt`. Everything is logged in `logs\`.

## Release a version

`RELEASE.bat "What changed"` commits everything, gives it the version number in `project.godot` (or the next one free) and
pushes it. GitHub then builds the game, the server and an installer for each, and puts them on the Releases page, in about ten minutes.

`EXPORT.bat` builds the same thing here, in `export\`. The first time, it downloads about 1 GB of Godot's export files. It
makes the installer too if Inno Setup is installed: `winget install --id JRSoftware.InnoSetup -e`

## What is in it

- **Maps:** Harrow Valley, Saltpan Airfield, Cinder Coast, Frost Pass, Ironworks, Larkspur Delta, Thornwood, Karst Citadel, Millfield, Whitestone Quarry, Oldhaven, Redstone Canyon, Tel Amara, Eagle Redoubt, Garden Quarter
- **Modes:** Conquest, Breakthrough, Hold the Line, Team Deathmatch, Point Defence, Assault, Front Line, Flashpoint, Sabotage, Sandbox
- **Training:** seventeen short lessons on a quiet practice ground, from the main menu
- **Squad missions:** fifteen of them, three to a chapter, on six small maps. You and five others have a list of orders: destroy, eliminate, take, free, hold, get away. Nobody is replaced on either side, the guards do not know you are there until you are seen or heard, and the story moves on with each one. Each earns a perk for the big battles: some are always on, others you call for with T, such as naval guns, a bomber flight or a tank
- **Medals:** three on every squad mission, for staying unseen, losing nobody and quick work. Each is worth a supply
- **Music:** a theme in the menus, a quiet pulse while you are unnoticed, and something faster when you are not
- **Campaign:** five chapters of twelve territories, with a story told as you go. Each chapter has a plan of eleven steps, battles and squad missions in the order of the story, ending at the enemy headquarters; three more places are optional. A failed attack keeps the ground it won. The enemy only strikes back after a defeat, and scouts warn you first. Seven kinds of battle to attack in and three to defend in. Five difficulty levels, changeable between battles; the enemy also gets better with every chapter
- **Classes:** assault, medic, engineer and recon, each with weapons, sights, attachments and paint to unlock
- **Map editor:** lay out your own battlefield from the main menu, then save and play it
- **Vehicles:** scout car, truck, carrier, tank, flak gun, gunship, transport helicopter, fighter, strike plane, landing boat, patrol boat
- **Soldiers with their own ideas:** most play the objective, but some hunt for kills, sneak round the back, sit on a hill with a rifle, charge straight in or hang back. The death camera tells you which kind got you
- **The AI page** of the setup screen: skill, how accurately each side shoots, how vehicle crews drive, and the mix of play styles
- **Supplies:** friends throw medic and ammo bags to whoever needs them, you first. The fallen leave ammunition you can walk over to pick up
- **Attachments:** a sight, muzzle, underbarrel and magazine for every main weapon, unlocked by level. The **Loadout** screen, in the main menu and while you wait to deploy, shows the gun in the round, what each attachment changes, damage over distance and where shots land
- **Your squad:** six soldiers who follow you, ride with you and take orders
- **Conditions:** day, dusk or night, with clear sky, overcast, fog, rain, storm or snow. The AI sees less in the dark and in bad weather
- **Destruction:** walls, crates, sandbags and trees break, and buildings collapse when enough walls are gone. Shells punch holes in walls, bombs leave craters, and six bridges, at Frost Pass and Larkspur Delta, can be brought down

**Vehicles:** pick one on the deploy screen to start in its driving seat, or walk up to one and press E. If your side is
using it, you take over from the AI driver wherever it is.

**Command wheel:** attack, hold, follow or fight freely, plus mortars, smoke, ammunition and a medic.

**Buildings:** the larger houses, flats, factories and bunkers have stairs. The AI uses them as well.

**Breakthrough:** the attackers must take each pair of objectives before the next pair opens. Hold the Line is the same
battle with you defending. A side close to losing gets one last push, with heavy bombers and extra armour.

**Medics:** a fallen soldier can be revived for a short while. AI medics come for you too, so wait rather than redeploy
if the screen says one is coming. Playing as a medic, press E beside a fallen friend. 3 throws a medic bag: it heals everyone near it, you included.

**After you die:** a camera shows who got you. Then deploy at a base, an objective, a vehicle, a squad mate or your own beacon.

**Settings:** press Esc in a battle, or choose Settings or Controls in the main menu. Every key can be changed.

In Sandbox, press Esc on foot to place any vehicle in front of you.

## On foot

| Key | Action |
|---|---|
| W A S D, Shift, Space | Move, sprint, jump |
| Ctrl or C | Crouch. While sprinting, slide |
| Z | Lie down or get up |
| Space, facing something | Vault, climb on, or go through a window |
| Alt with A or D | Lean around a corner |
| Mouse, left / right button | Look, fire / aim |
| R, F | Reload, melee. Breaking into a sprint cancels a reload |
| G | Throw a grenade. Hold it and the fuse burns in your hand (3.2 seconds in all), so it goes off sooner after you let go |
| 3 | Throw or use your class's gear at once: medic or ammo bag, mines, repair kit, motion sensor or beacon |
| Q, tapped | Spot enemies near the crosshair, for your whole side |
| Q, held | Squad orders: attack, defend, follow and more. Move the mouse to choose and let go. Look at an objective's marker first to send them there |
| M, L | Full map, lamp |
| 1, 2, 4 or wheel | Primary, pistol, rocket launcher if carried |
| E, X | Enter or leave a vehicle, change seat |
| Tab, K, Esc, F3 | Scores, redeploy, pause, performance |

A game controller works as well: plug it in and press any button on it. The Controls tab lists what each button does.
**Settings** has five strengths of aim assist for it, from off to very strong, and a turn speed. It never affects the mouse.

If you ever get wedged somewhere, pause and choose **I'm stuck**: it puts you on open ground a few steps away. It works once every 15 seconds.

## If it runs slowly

Main menu, Settings, **Find the best settings for this PC** tries each preset and keeps the best that runs smoothly. The game also
lowers the drawing resolution by itself in heavy scenes to hold the frame rate you choose. On graphics built into the
processor, also try **Lighter renderer** on the same page, then restart. `CHECK.bat` times both renderers and saves the
results in `logs\bench.txt`.

## Voices and pictures

`VOICES.bat` makes the radio messages with a Windows voice, once. To use your own, record over the files in `sounds\voice`.

Photo mode is on the pause menu. Pictures go to the `photos` folder. The radio can be switched off in Settings.

## In vehicles

| Vehicle | Controls |
|---|---|
| Ground and boats | W A S D drives, mouse aims, right mouse is the gun sight |
| Helicopters | W A S D moves, Space climbs, C descends, mouse turns |
| Planes | W and S set the throttle, mouse steers, left mouse fires guns, G fires rockets or drops bombs |

To take off, hold W and look up once you pass 100 km/h. E in the air bails out, and a parachute opens by itself.
Vehicles repair and rearm when stopped at your base or on an objective your side holds. So does your own ammunition.

## Change it without code

See `docs/MODDING.md` for maps, weapons, vehicles, armies and saved setups. The code is described in
`docs/ARCHITECTURE.md`, and what is left to do in `docs/ROADMAP.md`.
