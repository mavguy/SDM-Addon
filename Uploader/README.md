# SDM Uploader (optional)

Sends the SDM addon's website export to sdmguild.com. Members don't need it to use the addon.
One member running it (an officer, say) is enough for the whole guild's data to reach the site.

1. In game, open SDM's Options and turn on **Website export**. Log out once.
2. Copy `uploader.config.example.json` to `uploader.config.json` and put in the upload token an
   officer gives you. Leave `savedVariables` empty to have it found automatically, or point it at
   `...\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\SDM.lua`.
3. Double-click **Start SDM Uploader.cmd**. It watches for logouts and sends each new snapshot.
   Leave the window open while you play.

`SDM-Uploader.ps1 -Once` sends the current snapshot and stops; `-DryRun` shows what it would send
and sends nothing.

The upload token is a password: keep `uploader.config.json` private and out of git.
