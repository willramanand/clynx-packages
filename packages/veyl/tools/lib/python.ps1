function Get-ProjectPython {
    if ($env:GPUI_C3_PYTHON) {
        if (!(Test-Path -LiteralPath $env:GPUI_C3_PYTHON)) { throw 'GPUI_C3_PYTHON does not point to an interpreter.' }
        return $env:GPUI_C3_PYTHON
    }
    foreach ($name in @('python', 'python3')) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($command -and $command.Source -notlike '*\Microsoft\WindowsApps\*') { return $command.Source }
    }
    foreach ($directory in @($env:LOCALAPPDATA, "$env:USERPROFILE/AppData/Local") | Select-Object -Unique) {
        $installed = Get-ChildItem "$directory/Programs/Python/Python*/python.exe" -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -First 1
        if ($installed) { return $installed.FullName }
    }
    throw 'Python 3 is required. Set GPUI_C3_PYTHON to its executable path.'
}
