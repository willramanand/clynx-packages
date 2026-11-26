function Get-ProjectSources($Root, $Config, $Backend) {
    $sources = @()
    foreach ($directory in @($Config.commonDirectories) + @($Backend.sourceDirectories)) {
        $sources += Get-ChildItem (Join-Path $Root $directory) -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName
    }
    foreach ($file in $Config.commonFiles) { $sources += Join-Path $Root $file }
    return $sources
}

# c3c `compile` expands a directory argument recursively to the files whose
# names end in .c3, .c3i or .c3t (case-sensitive suffix) and skips nested
# directories whose names start with '.'. Probed on c3c 0.8.5; re-probe on a
# toolchain bump. Other extensions (.c, .h, .C3, ...) are ignored.
$script:C3InputSuffixes = @('.c3', '.c3i', '.c3t')

function Test-C3InputFile([string]$Name) {
    foreach ($suffix in $script:C3InputSuffixes) { if ($Name.EndsWith($suffix, [StringComparison]::Ordinal)) { return $true } }
    return $false
}

function Get-C3DirectoryInputs([string]$Base, [string]$Relative) {
    # Mirrors c3c's directory expansion (see above); returns base-relative paths.
    $full = Join-Path $Base $Relative
    foreach ($file in [IO.Directory]::EnumerateFiles($full)) {
        $name = [IO.Path]::GetFileName($file)
        if (Test-C3InputFile $name) { "$Relative/$name" }
    }
    foreach ($directory in [IO.Directory]::EnumerateDirectories($full)) {
        $name = [IO.Path]::GetFileName($directory)
        if ($name.StartsWith('.')) { continue }
        if ([IO.File]::GetAttributes($directory) -band [IO.FileAttributes]::ReparsePoint) { throw "C3 input directory contains a link: $Relative/$name" }
        Get-C3DirectoryInputs $Base "$Relative/$name"
    }
}

function Expand-C3InputArguments([string[]]$Arguments, [string]$Base = (Get-Location).ProviderPath) {
    # The exact file set c3c compiles for these arguments, as base-relative
    # forward-slash paths (absolute when outside $Base).
    $base = [IO.Path]::GetFullPath($Base)
    foreach ($argument in $Arguments) {
        $full = [IO.Path]::GetFullPath($(if ([IO.Path]::IsPathRooted($argument)) { $argument } else { Join-Path $base $argument }))
        $relative = [IO.Path]::GetRelativePath($base, $full).Replace('\', '/')
        $outside = [IO.Path]::IsPathRooted($relative) -or $relative -eq '..' -or $relative.StartsWith('../')
        if ([IO.Directory]::Exists($full)) {
            if ($outside) { throw "C3 input directory outside compile root: $argument" }
            Get-C3DirectoryInputs $base $relative
        } elseif ($outside) { $full.Replace('\', '/') } else { $relative }
    }
}

function Get-C3InputArguments([string[]]$Paths, [string]$Base = (Get-Location).ProviderPath) {
    # Collapse a C3 file list into directory arguments wherever a directory's
    # complete c3c expansion equals the requested files under it, so the
    # compile line no longer grows with file count (Windows limit: 32,767
    # chars). Files that do not fill a directory stay explicit. Throws unless
    # the result expands to exactly the requested set.
    $base = [IO.Path]::GetFullPath($Base)
    $requested = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $tops = [Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $Paths) {
        $entry = @(Expand-C3InputArguments @($path) $base)
        if ($entry.Count -ne 1 -or [IO.Directory]::Exists($(if ([IO.Path]::IsPathRooted($path)) { $path } else { Join-Path $base $path }))) { throw "C3 input must be one file: $path" }
        $relative = $entry[0]
        if (!$requested.Add($relative)) { continue }
        if ([IO.Path]::IsPathRooted($relative) -or $relative.IndexOf('/') -lt 0) { continue }
        $tops.Add($relative.Substring(0, $relative.IndexOf('/'))) | Out-Null
    }
    $covered = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $directories = [Collections.Generic.List[string]]::new()
    function Reduce-C3Directory([string]$Relative) {
        # True when every c3c-visible file under $Relative is requested.
        $full = Join-Path $base $Relative
        $children = [Collections.Generic.List[object]]::new()
        # Missing inputs stay explicit so c3c reports them as before.
        if (![IO.Directory]::Exists($full)) { return @{ Relative = $Relative; Complete = $false; Any = $false; Children = $children } }
        $complete = $true; $any = $false
        foreach ($file in [IO.Directory]::EnumerateFiles($full)) {
            $name = [IO.Path]::GetFileName($file)
            if (!(Test-C3InputFile $name)) { continue }
            $any = $true
            if (!$requested.Contains("$Relative/$name")) { $complete = $false }
        }
        foreach ($directory in [IO.Directory]::EnumerateDirectories($full)) {
            $name = [IO.Path]::GetFileName($directory)
            if ($name.StartsWith('.')) { continue }
            if ([IO.File]::GetAttributes($directory) -band [IO.FileAttributes]::ReparsePoint) { $complete = $false; continue }
            $child = Reduce-C3Directory "$Relative/$name"
            if ($child.Any) { $any = $true }
            if (!$child.Complete) { $complete = $false }
            $children.Add($child)
        }
        return @{ Relative = $Relative; Complete = $complete; Any = $any; Children = $children }
    }
    function Select-C3Directories($Node) {
        if ($Node.Complete) {
            if ($Node.Any) { $directories.Add($Node.Relative); foreach ($file in Get-C3DirectoryInputs $base $Node.Relative) { $covered.Add($file) | Out-Null } }
            return
        }
        foreach ($child in $Node.Children) { Select-C3Directories $child }
    }
    foreach ($top in $tops) { Select-C3Directories (Reduce-C3Directory $top) }
    $arguments = @($directories) + @($requested | Where-Object { !$covered.Contains($_) } | Sort-Object)
    $expanded = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($file in Expand-C3InputArguments $arguments $base) { if (!$expanded.Add($file)) { throw "C3 input argument overlap: $file" } }
    if (!$expanded.SetEquals($requested)) { throw 'C3 directory arguments do not reproduce the requested file set.' }
    return $arguments
}
