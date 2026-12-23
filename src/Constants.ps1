# Single source for addresses and limits.
$DevKitRepo = 'keremuss/dev-kit'
# DevKit downloads itself again to start as administrator. It must get the release that is running, not a newer or older one.
$DevKitScriptUrl = "https://github.com/$DevKitRepo/releases/$(if ($DevKitVersion) { "download/$DevKitVersion" } else { 'latest/download' })/devkit.ps1"
$DevKitListRepo = 'devkit-list'
$DevKitListFile = 'devkit.json'
$DevKitMaxListBytes = 65536
$DevKitMaxListApps = 200
$DevKitMaxUrlLength = 2000 # Windows shortcut files hold about 2080 characters.
$DevKitHttpTimeoutSeconds = 15
$DevKitKeepLogs = 10
