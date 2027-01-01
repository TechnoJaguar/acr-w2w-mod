# ACR W2W

Wheel to wheel for Assetto Corsa Rally: up to 10 of you on the same stage at the same time, seeing each other's real cars. No server to rent and no port to open: one of you hosts, the others type a code. Unofficial fan tool. No game file is changed.

This is a fork of [ACR W2W by KnedlOF](https://github.com/KnedlOF/ACR_W2W_muliplayer), who made the mod. It starts from version 0.9.3 and is now at **0.10.0 RC10**, a test version that has not been run in the game yet. **Everybody in a race needs RC10, RC7 or RC6:** RC5 and older versions can't race with them.

**[Download 0.10.0 RC10](../../releases/tag/v0.10.0-rc.10)** (test version) or see [what's new](#whats-new-since-093)

The original author's channels:

[![YouTube](https://img.shields.io/badge/YouTube-FF0000?style=for-the-badge&logo=youtube&logoColor=white)](https://www.youtube.com/@KnedlOF) [![Discord](https://img.shields.io/badge/Discord-5865F2?style=for-the-badge&logo=discord&logoColor=white)](https://discord.com/invite/FfVAAgvqkJ) [![Ko-fi](https://img.shields.io/badge/Ko--fi-FF5E5B?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/knedlof)

The others' cars are the game's own cars: their springs work, they dive when braking and lean in bends, their wheels lock and spin, and they throw up snow, dust and mud. You see their headlights, brake lights and flames from the exhaust, and they knock over cones, signs and poles. **You can hit each other:** a knock is shared between the two cars by weight and speed, with the sound and the damage that go with it, and nobody drives through anybody. Over the internet too, both of you get the same knock.

What the game doesn't allow is a second driver at the pedals. So the others' cars are shown where they really are instead of being driven on your PC, and their driver's hands don't move. You hear the car nearest to you in full (engine, exhaust, turbo, gearbox and tyres), the next one's engine and exhaust, and only the engine of the third: more at once makes the game's sound crackle. Damage is shown on everybody's car: doors, bonnets and bumpers that hang or are gone. Dents are only seen on your own car.

## What's new since 0.9.3

**Playing together**
- **No port forwarding.** The host gets an 8-letter code, and the code is all the others need. The PCs find each other and talk directly; where a router doesn't let them, the race's packets are passed on for them.
- **Server browser.** A race is private unless the host makes it public. Public races are listed in the game with the host's name and joined with one click.
- **The race goes on when the host leaves.** Another player's PC takes over, with the same clock, laps, times and places. Who drops out can come back to the same place.
- **Up to ten players** instead of four, the host counted.
- **Remove a player,** from the pause menu or with REMOVE beside the name on the page. **New code** asks whether the others stay or everybody goes.

**On the road**
- **Both players get the same hit.** One of the two PCs decides, so a knock no longer turns out differently on each side. So far measured in simulations only.
- **Smoother cars.** They are shown closer to where they are on slow or uneven lines, and your own car's place is sent about 64 times a second at any frame rate above that, instead of 33 to 48.
- **Ping** of every player beside the road, amber above 80 ms and red above 150.
- Gearbox, turbo and tyre sounds of the others' cars now follow what the car does.

**Put right**
- Results come when everybody who is still driving is in, and no longer wait for somebody who has stopped.
- The results sheet doesn't cover the screen of a player who is still driving.
- Back on the road and contact work again right after a change of stage.
- One car that can't be shown no longer stops the others from being shown, and a car the game made anew comes back whole.
- A car that was silent for some seconds isn't solid at once.
- The others' cars stay in sight in the pause menu.
- Installing a newer version keeps your settings.

**Harder to spoil**
- The host doesn't pass on a car that is where no car can be, and numbers and packets from outside are checked before they are used.
- Nobody can pose as the host to start or stop a race, and a race changes hands only when its host hands it over or is really gone.
- Who was removed stays out, also after a new code or under a new host.

**New in RC10**
- **Less lag when you hit another car.** In RC7 the game could stand still for up to two and a half seconds at a hit, on the PC of whoever had the hit. The mod no longer searches the whole game after such a moment and looks for the others' lights less often. With up to six other cars that is gone in our race; with seven or more it can still happen, and that is being worked on.
- **Softer hits for motion seats.** A hard hit reaches your car over 0.15 seconds, no longer all at once. A motion seat got 20 to 190 g from the game's telemetry at a hit.
- **Triple screens: the Wheel to Wheel page is on the middle monitor.** It was on the left one.
- **The log says more.** Should the picture stand still again, `w2w.log` says for how long, whether it was the mod, and which part of it. After a crash of the game, the next log says at which step of the mod it was, if it was the mod's.

**New in RC7**
- **Test drivers drive again in a full race.** In RC6 all of them could stop for good as soon as a car was no solid one for player 8 or 9. Only the host needs RC7 for this.
- **Smaller list of players during the race.** It takes a little over half the room it did.
- **Brake lights on the others' cars.** They could not be seen. The mod now uses the game's own switch for them, makes them as bright as on your own car, and puts them on again should the game switch them off.

**New in RC6**
- **Up to ten players,** the host counted, instead of six. The lists beside the road, in the pause menu, on the page and in the results have room for all of them.
- **Less to send.** With ten cars the host would send 81 streams of car places. Cars more than 150 m apart now hear of each other half as often, more than 400 m apart a quarter as often, and the list of players only goes out when something in it has changed. In a test with ten players the host sent about 7 Mbit/s with all cars within 90 m and about 2 Mbit/s with 300 m from one to the next.
- **The five nearest cars get the most work.** Further ones have their wheels moved less often and no name over them.
- The host can add up to nine test drivers.
- The log says how many other cars there were and how long the mod took for each picture.

**New in RC5**
- **Choose the cars together.** As soon as the host has picked the stage, everybody goes to the car page, picks at the same time and sees what the others take. You can change your car until the host starts. How the mod reads your choice from the game is not tried yet: if it can't, the others see your car on the stage, as before.
- **Laps on maps from mods that go round without saying so.** The host sets them before the first drive, and they count if the road goes round.
- **No more false "another version of this stage"** for a map from a mod whose length was measured a little differently on another PC: up to 50 m is the same map.
- **Triple screens:** the list with everybody's place, gap and ping is on the middle monitor, and so are the list of chosen cars and the host's list for removing a player. On a single screen nothing moves.
- The **REMOVE** button can be read on HDR screens.
- The host's log says who has finished, in what time, and whom the results are waiting for.

**New in RC4**
- **It starts after a download with a browser.** Windows marks such files, and RC3 then didn't start its network part and gave no reason. If the network part doesn't start, the Wheel to Wheel page now says why.
- **Stages from mods.** When a player lacks the host's stage, the page tells whether it has to be installed or whether the game only has to be started again, and the host sees it too.
- **The results can be closed,** with **CLOSE**, Enter, or B on a controller.
- **The host's name** in the server browser. The browser says when its list is old, and the page shows the mod's version and asks you when a newer one is out.
- The **Laps** row is always there for the host and says when a stage has none.
- An error that could stop the others' cars for one picture after a jump is gone.

**When something is off**
- The mod writes `w2w.log` in its own folder. Codes, IP addresses, keys and folder names are taken out of it. Player names can be in it. Share only that file, never the `link` folder.

### Tried so far, and not yet

- RC6 has been raced over the internet by four people with six test drivers, on a map from a mod. The people drove it to the end, the test drivers stood still, which RC7 puts right. The mod itself took 1.17 ms per picture with nine other cars.
- RC7 has been raced by four people with five test drivers, which drove this time, and the brake lights on the others' cars can be seen. Ten people have not raced each other.
- RC10 has **not been run in the game yet**. A test build with the same changes against the lag (RC8, not published) has been raced by one player with six test drivers: eight touches, no standstill, 61 pictures a second. In a later race with more cars the game still stood still for up to 1.6 seconds.
- RC10 passes all 342 of its checks on Windows, and has joined the build before it both ways. The connection through the live service, directly and passed on, was last checked with RC8.
- Not seen in the game yet: the softer hits, the page on the middle monitor, and the smaller list from RC7.
- How many frames per second the game keeps with nine other cars has not been measured. Nine whole cars cost something: race with fewer if your PC is near its limit.
- From RC5, not confirmed in the game yet: whether the players see each other's chosen cars, where the lists are on triple screens, the REMOVE button on HDR screens, and laps on maps from mods that go round without saying so.
- A real race with the packets passed on has not been driven yet.

### Known limits

- With seven or more other cars the game can still stand still for a moment, at a hit or while the mod looks after the cars' bodies. Up to six were fine.
- The game crashed once on the RC8 test build while the other cars were being made at the start of a stage. Which mod caused it isn't known: two others were loaded. RC10 doesn't fix that, but its log would name the step.
- **Everybody in a race needs RC10, RC7 or RC6.** RC5 and older versions can't join either, and the other way round.
- The host needs a good upload: about 7 Mbit/s for ten cars close together.
- A race joined by address instead of by code can't be carried on by another player when the host leaves.
- Now and then the game itself puts a car back, also near the start or at speed near the edge of the road. What sets it off is not known yet; the log says when it happens.
- The race's packets are not encrypted, and the two IDs the service uses for bans are only what the mod itself reports.
- After a hit, your car can get a small second push when the two PCs agree on it.

## The join service

Races by code and the server browser use a small service on Cloudflare at `acrw2w.simmsp.com`, run by the owner of this fork. Its source is in `tunnel/worker`. The race itself runs between the players' PCs; only when they can't reach each other directly do its packets go through Cloudflare. While you host or join online, the mod sends it:

| What | Why |
|---|---|
| Your IP address and ports, as with any connection | so that the PCs can find each other. Who joins a race can see the host's, and the host theirs |
| From the host: the stage, laps, number of players, whether the race is public, the version of the mod, and, only while the race is public, the host's name in the game | for the server browser, and for the admin to see that the service works. The admin sees private races too, without their code |
| An ID made from a random number the mod keeps on your PC and the PC's name. It can't be read back from the ID | so that somebody who spoils races can be kept out |
| Your **Steam ID**, read from the Windows registry | the same, as a second mark, because the first changes when the mod's files are deleted |

No other player's name is sent, and none from a private race. Who takes over a public race from its host is listed without a name until they choose **PUBLIC** themselves. The IDs are gone when the race ends, except on the list of who is banned, and other players never see them. The service's admin can close a race and ban an ID. With the service out of reach the mod still works by address, see [Which address?](#which-address), and then nothing is sent to it.

## Install (everybody)

Download [ACR_W2W_RC10.zip](../../releases/download/v0.10.0-rc.10/ACR_W2W_RC10.zip), close the game, then pick one way:

**With the installer:** unpack the zip anywhere and double-click `Install.bat`. It finds the game through Steam, adds the mod loader (UE4SS) if you have none, and leaves your other mods alone. If Windows warns about it, choose **More info > Run anyway**.

**With ACR Launcher:** do not unpack the zip, drop it on the launcher's window and install **ACR W2W**. It adds the mod loader too if you have none.

**By hand:** in Steam, right-click the game > **Manage > Browse local files**, open `acr\Binaries\Win64` and unpack the zip into that folder. `dwmapi.dll` ends up next to `acr.exe`. If you already have UE4SS, for example from ACR Recce, only take the folder `ue4ss\Mods\ACR W2W`.

Then start the game from Steam as always. There is no extra program to open. A newer version installs the same way, over the old one.

To remove it, close the game and open `Uninstall.bat`, or delete `ue4ss\Mods\ACR W2W`. The mod loader stays, because other mods may use it.

## Race

1. In the game: **Multiplayer > Wheel to Wheel**.
2. **The host** presses **Host a race**. The page then shows a **code**: tell it to the others. It is covered, so nobody sees it on a stream; click to show it. If Windows asks about the firewall, allow it.
3. **The others** press **Join a race**, type the code, leave the IP address empty, and press **Join**. No port has to be opened in any router.
   Shorter: the host presses **Copy the invitation** and sends that line. Whoever has copied it, or just the code, finds it filled in under **Join a race**. An old code is not filled in again.
4. **The host** presses **To the stage** and picks the stage, the weather and the time of day. Only when the host has started the stage can the others press it too. They get the same stage, weather and time; only the car is theirs to choose.
5. When all are on the stage the race starts by itself: you are put on the grid, the engine is started and the car is locked until GO, as at the start of a normal stage.
6. While you drive, the **PLAYERS** board shows the order, how far away everybody is and the time of their last sector. A small mark in the player's colour floats over each car; the name joins it for a few seconds when a car comes into view or you change places, and close by there is nothing in the way at all.
7. After the finish drive on to the **marshal** and stop there, as in any rally. The leaderboard then shows everybody's times and sectors, and fills up as the others come in.
8. The host presses **F9** for another race.

**Replay:** open the pause menu and choose **Replay**. All cars are in it, and you can pause, rewind and jump as usual. The race goes on for you when you come back.

Off the road or on the roof? **Hold the game's respawn key** for a second (R, Y on a gamepad, or the button you set on your wheel).

The host can also set, with the mouse or with the arrow keys and Enter:

- **Starting order:** drag a player up or down in the list. Or choose **RESULT** (the last winner first) or **RANDOM**.
- **Seconds between cars:** a slider. Start one after another. Everybody's time counts from their own start.
- **Start by itself:** turn it off to start with F9 when you like.
- **Dust clouds behind cars**, for everybody: **FULL** as in the game, or **LESS**, which takes away the cloud of snow or dust that hangs behind the others, so you see past them. In the replay your own car has none either. Flying snow and stones stay.
- **Laps**, 1 to 20, on every stage that goes round, such as Livigno, also on circuits from mods. A map from a mod that doesn't say whether it goes round has them too: they count if its road does. Pick the stage in the game first, then set the laps on the Wheel to Wheel page; they can't be changed while you are on the stage. Everybody starts on the grid before the line, not in the pits. The race ends at the line after the last lap: stop anywhere, there is no marshal. Who cuts a corner is found again where they come back to the road; who leaves out half a lap has to drive it again.

Everybody starts every race with a whole car, also after a restart.

**With a controller:** the d-pad or the left stick moves and changes values, A presses, B goes back. An address can only be typed on a keyboard, but **Paste** works.

Everybody sets **Names over cars** for themselves: **SMART** as above, **ALWAYS** or **OFF**.

It runs in the game's Free Practice, but only when you go there with **To the stage**: Free Practice from the game's own menu stays as it always was. It can't touch the leaderboards or the game's own online mode. The game's own start procedure and penalties are off while you are in a race of ours.

**Stages from mods** work like the game's own: the host picks one, and everybody who has the mod too can join.

## Which address?

- **Same house:** nothing to do, the host's page shows the right address.
- **Over the internet:** the code is enough. A small service on Cloudflare introduces the PCs to each other, they then talk directly, and where a router doesn't let them, Cloudflare passes the race's packets on. The service sees the players' addresses while they connect.
- **Private or public:** a race is private by itself: only who has the code can join, and it is in no list. With **Who can join** on **PUBLIC** it stands in the **Server browser** of everybody else's Wheel to Wheel page, with your name, its stage, laps and number of players, and anybody can join with one click. Who joins a race can see the host's IP address, and the host theirs; so only make a race public if you are fine with showing your name and address. Back on **PRIVATE** it leaves the list, but who has seen the code can still use it until you press **New code**.
- **What the service gets to know:** see [The join service](#the-join-service).
- **Without the service:** everybody installs the same virtual network, such as Tailscale, before the host presses **Host a race**. The page shows an IP address and a short code when the service can't be reached.
- **Or with an open port:** in the same case the host turns on **Use public IP** on the page and gives the others that address and the code. The router must also pass UDP port 27960 on to the host's PC (port forwarding); the page shows to which address. To find the public address, the mod asks a public STUN server of Google or Cloudflare, and only when you turn this on.

Only give the address and code to people you know. If a code got into the wrong hands, press **New code**: the old one stops working at once, and who is in the race stays.

The race is open as long as the host is on the Wheel to Wheel page or on the stage. A host who does anything else in the game leaves the server browser at once, and a minute later the race is closed.

## Try it alone

Host a race and set **Test drivers** to 1 up to 9.

## If something is off

- **"Not the same version":** your version and the host's can't race together. Take the newest one, both of you. The Wheel to Wheel page shows yours at the bottom right.
- **It runs slower with others close by:** three more whole cars cost something. With three around you expect about a quarter less (88 down to 61-66 on our test PC, in Sweden). Up to ten can race; how fast it runs with nine around you has not been measured yet. Race with fewer if your PC is near its limit: the game draws every other car in full.
- **"The mod's network part didn't start":** the page says why. An antivirus program may have taken a file away, or Windows doesn't let the game write into the mod's folder.
- **No Wheel to Wheel tile:** the zip is unpacked in the wrong place. `dwmapi.dll` must be next to `acr.exe`.
- **A short hitch every second, even alone:** if you also use ACR Recce and moved its folder, open ACR Recce from the new place and put it in the game again.
- **A short hitch when others come or go:** the game's physics sorts them in. It passes after a few seconds.
- **"No answer from the host":** wrong address, or the host's firewall or router blocks the port.
- **"There is no way through to the host":** a network on the way blocks UDP altogether, as some offices and hotels do. Try another network.
- **"You don't have the host's stage":** the page says which one. Is it from a mod, such as Costa Brava, download and install that mod, then start the game again: it reads new stages only when it starts. A stage that ACR Launcher puts under **Mod stages** has to be installed with ACR Launcher. Everybody needs the same version of it. The host sees who doesn't have the stage, and can pick another one or start without them.
- **You don't see somebody:** they are on another stage, or not in Free Practice.
- **Somebody's car is a Citroen Xsara and shouldn't be:** they drive a car from a mod. Everybody sees the standard livery of a car, not your own.
- Don't use it together with the Recce mode of ACR Recce: pick the normal Free Practice.

## Is there a newer version?

The Wheel to Wheel page shows your version at the bottom right and asks you when a newer one is out, test versions too. **Get version** opens its download page in your browser, **Not now** puts the question away until you start the game again. When players with the new version can't race with yours, it says so. For that the mod reads one small file from this project on GitHub, once, when you open the page. It sends nothing about you, and it downloads and installs nothing by itself.

## For developers

`build.bat` builds the network library with the compilers that come with Windows, `test.bat` runs the checks, `package.bat` makes the zip, `setup` holds its installer. `src\Net.cs` is the network, `src\Bridge.cs` the link to the game, `src\InGame.cs` what the menu orders, `src\Tunnel.cs` the way from PC to PC by code, `tunnel\worker` the join service (Cloudflare Workers), `tunnel\lab` its tests with simulated routers, `lib` libjuice, which finds the direct line, `src\Door.il` how the game opens the library, `game\ACR W2W\Scripts` the part inside the game. UE4SS in `game\loader` is by its own authors, under the MIT License.
