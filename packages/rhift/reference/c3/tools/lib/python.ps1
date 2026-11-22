# Resolve a real Python 3 (not the WindowsApps stub). $env:RHIFT_PYTHON overrides. Dot-source, call Get-Python.
function Get-Python {
    if ($env:RHIFT_PYTHON) {
        if (!(Test-Path -LiteralPath $env:RHIFT_PYTHON)) { throw 'RHIFT_PYTHON does not point to an interpreter.' }
        return $env:RHIFT_PYTHON
    }
    foreach ($name in @('python', 'python3')) {
        $command = Get-Command $name -All -ErrorAction SilentlyContinue |
            Where-Object { $_.Source -notlike '*\Microsoft\WindowsApps\*' } | Select-Object -First 1
        if ($command) { return $command.Source }
    }
    $installed = Get-ChildItem "$env:LOCALAPPDATA/Programs/Python/Python3*/python.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if ($installed) { return $installed.FullName }
    throw 'Python 3 is required. Set RHIFT_PYTHON to its executable path.'
}
