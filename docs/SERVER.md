PLAYING WITH FRIENDS
====================

There are two ways to host, for up to eight people. The AI fills every other place on both sides.

1. From inside the game. Everything needed comes with it; there is nothing else to install.
   Pick a place or a squad mission in your campaign, or set up a single battle, and choose "Play with friends". That opens a
   lobby and waits. Your friends join, say when they are ready, and you start the battle. Anybody late can still join.
   Main menu > Play with friends > Host opens the lobby first and lets you choose the battle afterwards. The name, password
   and port are set there. The game runs on your PC while you play and closes when you leave.

2. With PolyBlock Server
   A separate program that keeps running whether you play or not. Install it on any Windows PC and start it with
   "Start server". Its settings open in your web browser. Close the server's window to stop it.

Everybody needs the same version of the game as the server, and the same mods.


SETTING UP POLYBLOCK SERVER
---------------------------
While the server runs, its settings are at http://127.0.0.1:24551 in a web browser on that PC.

 - Battles: the list the server goes through, over and over. Each has a map, a mode, a time of day and a weather. Add, remove
   and reorder them whenever you like, or press Play now. Turn the list off and whoever joined first chooses instead.
   A battle starts as soon as somebody joins, and the next one by itself after each result. Nobody has to be ready, and
   you can change sides from the pause menu.
 - Rules and AI: soldiers on each side, reinforcements, time limit, objectives, AI skill and accuracy, vehicles and weapons.
 - Players: name, password, how many can join, and whether everybody fights the AI together.
 - The top of the page shows who is playing, and can end the battle or remove somebody.

Saving does not interrupt anybody: the battle being fought keeps its rules, and the next one has the new ones. Only what is
under Connection needs the server to be started again.

The page only opens on the PC the server runs on. To use it from another PC in the house, give it a password under
Connection, start the server again, and open the server PC's address with :24551 after it. Any user name will do. It never
answers the internet. The password is not hidden from somebody who can watch your home network.

Everything is kept in server.cfg, next to the server, which can also be changed by hand while the server is stopped.


JOINING
-------
Main menu > Play with friends, type the address and choose Join. If the host changed the port, put it after a colon:
192.168.1.20:24600

Same home network: the lobby shows the host which address to give out. It usually starts with 192.168.

Over the internet, one of these:
 - A private network such as Tailscale, which everybody installs. Join at the host's Tailscale address. Nothing has to be
   changed on the router.
 - Tick "Ask my router to let friends in" (open_router=true for PolyBlock Server). If the router agrees, the address to
   give out is shown.
 - Open UDP port 24550 on the router by hand, pointing to the host's PC, and give out your public address.

Windows asks whether the game may use the network the first time you host. Friends can only join if you allow it.


WHAT YOU CAN PLAY
-----------------
 - Single battles, on any map and mode except Sandbox. Everybody picks a side in the lobby, so you can fight together or
   against each other. People can join in the middle.
 - The campaign and its squad missions, all on the same side. They come from the campaign of whoever is in charge, and
   the result is kept there. On a squad mission you share the lives, and everybody still standing has to reach the way out.

People are better soldiers than the AI, so the other side is made stronger for each of you: more soldiers, more reinforcements
and straighter shooting, and larger groups of guards on squad missions. In a single battle that only happens when one side has
more people than the other.

Whoever hosts is in charge. On PolyBlock Server it is whoever joined first, unless it goes through its list of battles.


SAFETY
------
Use a password if the server can be reached from the internet. Names and the password are not hidden from somebody who can
watch your network traffic, so do not use a password that you use anywhere else.
The server trusts players about where they stand and how much ammunition they have, within limits. That suits friends. It is
not meant for strangers who want to cheat.
