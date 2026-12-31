**A test version. It has not been run in the game yet.** Wheel to wheel for Assetto Corsa Rally, a fork of [ACR W2W by KnedlOF](https://github.com/KnedlOF/ACR_W2W_muliplayer), who made the mod.

## Install (everybody in the race)

1. Download **`ACR_W2W_RC3.zip`** below and close the game.
2. Unpack it anywhere and double-click **`Install.bat`**. If Windows warns about it, choose **More info > Run anyway**.
3. Start the game from Steam and open **Multiplayer > Wheel to Wheel**. The host presses **Host a race** and tells the others the code, they press **Join a race** and type it.

## What's new since 0.9.3

**Playing together**
- **No port forwarding.** The host gets an 8-letter code, and the code is all the others need. The PCs find each other and talk directly; where a router doesn't let them, the race's packets are passed on for them.
- **Server browser.** A race is private unless the host makes it public. Public races are listed in the game and joined with one click.
- **The race goes on when the host leaves.** Another player's PC takes over, with the same clock, laps, times and places. Who drops out can come back to the same place.
- **Up to six players** instead of four, as a trial.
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

**When something is off**
- The mod writes `w2w.log` in its own folder. Codes, IP addresses, keys and folder names are taken out of it. Player names can be in it. Share only that file, never the `link` folder.

### Not tried yet

- RC3 passes all 301 of its checks on Windows, and test players have joined through the live service, directly and passed on. It has **not been run in the game yet**. RC2, the version before it, has been raced by two PCs over the internet.
- Not seen in the game: the server browser, taking over from a host, removing a player, the same hit for both, the ping column, and more than two real players.
- Six players: how fast the game runs with five other cars around you is not known.
- A real race with the packets passed on has not been driven yet.

### Known limits

- Everybody in a race needs RC3. It can't play with 0.9.3 or with RC1 or RC2.
- It still calls itself 0.9.3, and its update notice looks at the original project, not at this one. Look here for newer versions of this fork.
- A race joined by address instead of by code can't be carried on by another player when the host leaves.
- On one slow laptop, RC2 moved the player's own car once in a race as if it had hit something. The cause is not known; RC3 writes it to the log when it happens.
- The race's packets are not encrypted, and the two IDs the service uses for bans are only what the mod itself reports.
- After a hit, your car can get a small second push when the two PCs agree on it.

## The join service

Joining by code goes through a small service on Cloudflare, `acrw2w.simmsp.com`, run by the owner of this fork. It gets your IP address, an ID made for your PC and your **Steam ID**, which it uses to keep out people who spoil races. Other players never see the two IDs. What is sent and why is in the [readme](https://github.com/TechnoJaguar/acr-w2w-mod#the-join-service).

SHA-256 of `ACR_W2W_RC3.zip`: `3ee9a9ad90d55d3f10c3da08c8362516b5fd3065fa4daa6cf5d0dad9673f4946`
