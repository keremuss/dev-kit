@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Internal functions, not a published module: -WhatIf support adds nothing here.
        'PSUseShouldProcessForStateChangingFunctions'
    )
}
