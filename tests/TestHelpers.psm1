Set-StrictMode -Version Latest

function Assert-Equals {
    <#
    .SYNOPSIS
    Compares Expected and Actual and throws a detailed failure message including test name, file name, and full path.
    #>
    param(
        [Parameter(Mandatory)]$Expected,
        [Parameter(Mandatory)]$Actual,
        [Parameter(Mandatory)][string]$TestName,
        [Parameter(Mandatory)][string]$TestFile
    )
    if ($Expected -ne $Actual) {
        $fileName = Split-Path -Leaf $TestFile
        throw "FAIL [$TestName] in $fileName ($TestFile): expected '$Expected', got '$Actual'"
    }
}

Export-ModuleMember -Function Assert-Equals
