# Single source for addresses and limits.
$DevKitRepo = 'keremuss/dev-kit'
$DevKitScriptUrl = "https://github.com/$DevKitRepo/releases/latest/download/devkit.ps1"
$DevKitListRepo = 'devkit-list'
$DevKitListFile = 'devkit.json'
$DevKitMaxListBytes = 65536
$DevKitMaxListApps = 200
$DevKitMaxUrlLength = 2000 # Windows shortcut files hold about 2080 characters.
$DevKitHttpTimeoutSeconds = 15
$DevKitKeepLogs = 10
