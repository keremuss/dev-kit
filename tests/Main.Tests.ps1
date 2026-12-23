BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
}

Describe 'Start' {
    BeforeEach {
        Set-DevKitLanguage en
        Mock Test-DevKitElevated { $false }
        Mock Start-DevKitElevated {}
        Mock Show-DevKitMessage {}
    }
    It 'asks for permission once' {
        Start-DevKit
        Should -Invoke Start-DevKitElevated -Times 1 -Exactly
        Should -Invoke Show-DevKitMessage -Times 0
    }
    It 'does not restart itself forever when Windows gives no permission' {
        $DevKitOriginSid = 'S-1-5-21-1'
        Start-DevKit
        Should -Invoke Start-DevKitElevated -Times 0
        Should -Invoke Show-DevKitMessage -Times 1 -ParameterFilter { $Text -eq (Get-DevKitText 'uacDenied') }
    }
    It 'a second start brings the open window forward instead of showing a message' {
        Mock Test-DevKitElevated { $true }
        Mock Enter-DevKitSingleInstance {}
        Mock Send-DevKitShowSignal { $true }
        Start-DevKit
        Should -Invoke Send-DevKitShowSignal -Times 1 -Exactly
        Should -Invoke Show-DevKitMessage -Times 0
    }
    It 'explains itself when the open window cannot be reached' {
        Mock Test-DevKitElevated { $true }
        Mock Enter-DevKitSingleInstance {}
        Mock Send-DevKitShowSignal { $false }
        Start-DevKit
        Should -Invoke Show-DevKitMessage -Times 1 -ParameterFilter { $Text -eq (Get-DevKitText 'alreadyRunning') }
    }
    It 'explains a refused permission prompt' {
        Mock Start-DevKitElevated { throw 'canceled' }
        Start-DevKit
        Should -Invoke Show-DevKitMessage -Times 1 -ParameterFilter { $Text -eq (Get-DevKitText 'uacDenied') }
    }
}
