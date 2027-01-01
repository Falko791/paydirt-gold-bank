# Gold Bank for The Gold Nugget

Turns the gold you wash with **The Gold Nugget**, a gold mining mod for Dirt Town, into money on your account.

![The Gold Bank with gold waiting](docs/gold-bank.png)

![The wash-up: mats rinsed, sand shaken off the gold, the jar fills](docs/wash-up.gif)

Mods in Dirt Town cannot pay out money. So the wash plants of the mod write a receipt into the game's own log each time you rinse a mat. The Gold Bank reads those receipts after you play and adds their worth to your account.

When you cash in, you watch the clean-up: the mats are rinsed, the shaker table parts the sand from the gold and the jar fills. At the end it tells you how many ounces you got, how many m³ of gravel you washed since the last clean-up and what the ground averaged in ounces per 100 m³. A click skips it.

It is optional. The mod works without it, you just count ounces instead of cash.

## How to use it

1. [Download the ZIP](https://github.com/Falko791/the-gold-nugget-gold-bank/archive/refs/heads/main.zip) and unpack it anywhere.
2. Play Dirt Town with The Gold Nugget mod. Wash gravel, stop the plant, rinse the mat.
3. Close Dirt Town.
4. Double-click **Gold Bank.cmd** and press **Cash in**.

It needs Windows 10 or 11 and nothing else. Windows may warn you because the file came from the internet. The window is in English or German, following Windows.

An ounce pays $1,000, less what your machines cost to run. You can change that in the window, from $50 to $10,000.

## The operations book

![Everything mined, hours and running costs](docs/operations-book.png)

**Operations book** keeps count over every payout: ounces, m³ of gravel, what the gold is worth, what running everything cost and what is left as profit.

- **Machines:** hours and tonnes come from the game's own logbook, so machines from other mods are in it too. The game counts the time you sit in the seat with the engine running.
- **Wash plants** have no seat. They report their running time themselves, from mod version 9.
- **Costs** come off your gold when you cash in. They never touch the money you already have: if the costs are higher than the gold, you get nothing this time and the rest waits for the next gold.
- **Hourly rates** are a starting guess, change them with the buttons in each row. A new rate counts for new hours only. 0 leaves a machine out.
- **It starts counting** the first time you open this version. Earlier hours are shown as the total but cost nothing.

## What it does to your files

There is no .exe and no .dll here, only scripts you can read. Everything that touches a file is in [src/Core.ps1](src/Core.ps1). The animation is in [src/Scene.cs](src/Scene.cs), which Windows compiles in your temp folder when the window opens. If that is not allowed on your PC, you only miss the animation. Its machines are pictures in [src/art](src/art), made in Blender from [art/scene.py](art/scene.py). You do not need Blender to use the Gold Bank.

| | Where, below `%APPDATA%\Dirt Town\<your number>` |
|---|---|
| Reads | `log\run.*.log`, for the mod's receipt lines |
| Reads | `player\logbook.toml`, for hours and tonnes of your machines |
| Changes | `player\owned.toml`, only the line `credits = ...` |
| Creates | `goldbank\`, with the list of paid receipts, the operations book and a backup of `owned.toml` from before each payout |

- It never goes online and does not touch the game or its memory.
- It refuses to pay while Dirt Town is running.
- If `owned.toml` does not look as expected, it changes nothing.

To undo a payout, close the game and copy the newest file from `goldbank\backups` over `player\owned.toml`.

`Gold Bank.cmd` starts PowerShell with `-ExecutionPolicy Bypass`. That applies to this one window and lets Windows run a script that is not signed. It does not change your settings.

## Good to know

- **Multiplayer:** the receipt lands in the log of the player who rinses the mat, so that player gets the money.
- **The average** needs mod version 8 or newer. Receipts from version 7 still pay, but do not say how much was washed.
- **Old saves:** if you rinse, reload an older save and rinse again, both receipts count.
- **Wait too long and it is gone:** the game deletes old logs after a while, and unpaid receipts go with them.
- **Steam Cloud:** if Steam asks which files to keep after a payout, choose the ones on this computer.
- **Game updates** can change the account file. The Gold Bank then stops instead of guessing.

## Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Core.Tests.ps1
```

They run on a made-up profile in the temp folder, never on yours.

## Kurz auf Deutsch

Die Gold Bank macht aus dem Gold des Mods „The Gold Nugget“ Geld auf deinem Dirt-Town-Konto. ZIP herunterladen und entpacken, spielen, Matte spülen, **Dirt Town schließen**, dann `Gold Bank.cmd` doppelklicken und auszahlen. Am Ende steht, wie viele Unzen es waren, wie viel m³ Paydirt seit der letzten Waschung durchliefen und der Schnitt je 100 m³. Geändert wird nur die Zeile `credits` in `player\owned.toml`, und vorher wird eine Sicherung angelegt. Im **Betriebsbuch** stehen die gesamte Förderung, die Laufzeit aller Maschinen (auch aus anderen Mods), die Betriebskosten und der Gewinn. Die Maschinenkosten gehen beim Auszahlen vom Gold ab, nie vom Konto.

---

Unofficial fan project, not connected to the makers of Dirt Town. [MIT License](LICENSE).
