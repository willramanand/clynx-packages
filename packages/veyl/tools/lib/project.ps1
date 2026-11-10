function Get-ProjectSources($Root, $Config, $Backend) {
    $sources = @()
    foreach ($directory in @($Config.commonDirectories) + @($Backend.sourceDirectories)) {
        $sources += Get-ChildItem (Join-Path $Root $directory) -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName
    }
    foreach ($file in $Config.commonFiles) { $sources += Join-Path $Root $file }
    return $sources
}
