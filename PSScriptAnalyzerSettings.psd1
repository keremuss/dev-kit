@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Internal functions, not a published module: -WhatIf support adds nothing here.
        'PSUseShouldProcessForStateChangingFunctions'
        'PSUseSingularNouns'
        # The files are joined into one script and callbacks read outer variables; the rules below see one scope at a time.
        'PSUseDeclaredVarsMoreThanAssignments'
        'PSReviewUnusedParameter'
    )
}
