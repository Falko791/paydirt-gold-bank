# Paydirt Gold Bank

Turns the gold you wash with the **Paydirt** mod for Dirt Town into money on your account.

![The Gold Bank with gold waiting](docs/gold-bank.png)

Mods in Dirt Town cannot pay out money. So the wash plants of the Paydirt mod write a receipt into the game's own log each time you rinse a mat. The Gold Bank reads those receipts after you play and adds their worth to your account.

It is optional. The mod works without it, you just count ounces instead of cash.

## How to use it

1. [Download the ZIP](https://github.com/Falko791/paydirt-gold-bank/archive/refs/heads/main.zip) and unpack it anywhere.
2. Play Dirt Town with the Paydirt mod. Wash gravel, stop the plant, rinse the mat.
3. Close Dirt Town.
4. Double-click **Gold Bank.cmd** and press **Cash in**.

It needs Windows 10 or 11 and nothing else. Windows may warn you because the file came from the internet. The window is in English or German, following Windows.

An ounce pays $1,000. You can change that in the window, from $50 to $10,000.

## What it does to your files

There is no .exe and no .dll here, only scripts you can read. Everything that touches a file is in [src/Core.ps1](src/Core.ps1).

| | Where, below `%APPDATA%\Dirt Town\<your number>` |
|---|---|
| Reads | `log\run.*.log`, for the mod's receipt lines |
| Changes | `player\owned.toml`, only the line `credits = ...` |
| Creates | `goldbank\`, with the list of paid receipts and a backup of `owned.toml` from before each payout |

- It never goes online and does not touch the game or its memory.
- It refuses to pay while Dirt Town is running.
- If `owned.toml` does not look as expected, it changes nothing.

To undo a payout, close the game and copy the newest file from `goldbank\backups` over `player\owned.toml`.

`Gold Bank.cmd` starts PowerShell with `-ExecutionPolicy Bypass`. That applies to this one window and lets Windows run a script that is not signed. It does not change your settings.

## Good to know

- **Multiplayer:** the receipt lands in the log of the player who rinses the mat, so that player gets the money.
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

Die Gold Bank macht aus dem Gold des Paydirt-Mods Geld auf deinem Dirt-Town-Konto. ZIP herunterladen und entpacken, spielen, Matte spülen, **Dirt Town schließen**, dann `Gold Bank.cmd` doppelklicken und auszahlen. Geändert wird nur die Zeile `credits` in `player\owned.toml`, und vorher wird eine Sicherung angelegt.

---

Unofficial fan project, not connected to the makers of Dirt Town. [MIT License](LICENSE).
