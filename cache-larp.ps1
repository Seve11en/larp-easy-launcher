param(
    [Parameter(Mandatory=$true)][string]$Source,
    [Parameter(Mandatory=$true)][string]$Destination
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$stableCommit = 'f2d29fea48a920b608c2e750d25ebfe06e0288c2'
$supported = @(
    '486050EC3B81A4688138F298DB549116249FFE67E558EEB55B51638903C4115C',
    '58454C4EAFF21B196BDA62B7CF78CE9BB6ED4C54C967F0E74287289A92209B95'
)

function Resolve-CacheInstallation([string]$Path) {
    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $build = Join-Path $root 'BUILD.txt'
    $exe = Join-Path $root 'bin\larp.exe'
    if (-not [IO.File]::Exists($build) -or -not [IO.File]::Exists($exe)) { throw '请选择原 LARP 安装目录。' }
    $marker = [IO.File]::ReadAllText($build)
    if ($marker -notmatch ('(?m)^Commit:\s*' + $stableCommit + '\s*$') -or
        (Get-FileHash -LiteralPath $exe).Hash -notin $supported) {
        throw '着色器缓存仅支持匹配的 LARP 1.3.0 Windows NVIDIA 官方版及懒人包。'
    }
    return $root
}

function Assert-LocalDirectory([string]$Path) {
    if ([IO.Directory]::Exists($Path) -and ([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint)) {
        throw '缓存路径带有目录链接。请直接选择实际安装目录。'
    }
}

function ConvertTo-ExtendedPath([string]$Path) {
    if ($Path.StartsWith('\\?\')) { return $Path }
    if ($Path.StartsWith('\\')) { return '\\?\UNC\' + $Path.Substring(2) }
    return '\\?\' + $Path
}

$sourceRoot = Resolve-CacheInstallation $Source
$targetRoot = Resolve-CacheInstallation $Destination
if ($sourceRoot -eq $targetRoot) { Write-Output '当前安装已在使用这份着色器缓存。'; return }
if (Get-Process -Name larp -ErrorAction SilentlyContinue) { throw '请退出 LARP 游戏再套用缓存。' }
$sourceCache = Join-Path $sourceRoot 'cache\shaders'
$targetCache = Join-Path $targetRoot 'cache\shaders'
foreach ($path in $sourceRoot,$targetRoot,(Split-Path -Parent $sourceCache),(Split-Path -Parent $targetCache),$sourceCache,$targetCache) {
    Assert-LocalDirectory $path
}
if (-not [IO.Directory]::Exists($sourceCache)) { throw '所选安装还没有生成着色器缓存。' }
$sourceCache = ConvertTo-ExtendedPath $sourceCache
$targetCache = ConvertTo-ExtendedPath $targetCache

$copied = 0
$kept = 0
$temporaryName = '.copy-' + [guid]::NewGuid().ToString('N') + '.tmp'
foreach ($shard in [IO.Directory]::EnumerateDirectories($sourceCache)) {
    $name = [IO.Path]::GetFileName($shard)
    if ($name -cnotmatch '^[0-9a-f]{2}$' -or ([IO.File]::GetAttributes($shard) -band [IO.FileAttributes]::ReparsePoint)) { continue }
    $targetShard = [IO.Path]::Combine($targetCache,$name)
    Assert-LocalDirectory $targetShard
    foreach ($entry in [IO.Directory]::EnumerateFiles($shard)) {
        $file = [IO.FileInfo]::new($entry)
        if ($file.Name -cnotmatch '^[0-9a-f]{62}$' -or $file.Length -eq 0 -or
            ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        $target = [IO.Path]::Combine($targetShard,$file.Name)
        if ([IO.File]::Exists($target)) { $kept++; continue }
        [void][IO.Directory]::CreateDirectory($targetShard)
        $temporary = [IO.Path]::Combine($targetShard,$temporaryName)
        try {
            [IO.File]::Copy($file.FullName,$temporary)
            [IO.File]::Move($temporary,$target)
            $copied++
        } finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
    }
}
if (($copied + $kept) -eq 0) { throw '所选目录里没有识别到可套用的着色器缓存条目。' }
Write-Output "着色器缓存已套用。新增 $copied 项，保留已有 $kept 项。"
