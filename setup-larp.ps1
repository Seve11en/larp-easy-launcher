param([string]$Archive)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$homeFolder = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$target = Join-Path $homeFolder 'Larp'
$archiveName = 'larp-v1.3.0-windows-FULL.zip'
$archiveHash = '4B8E5AA91FEB90FF199679624EFEF402DC9864D11773533FC7D075D734873BE7'
$officialExeHash = '486050EC3B81A4688138F298DB549116249FFE67E558EEB55B51638903C4115C'
$patchExeHash = '58454C4EAFF21B196BDA62B7CF78CE9BB6ED4C54C967F0E74287289A92209B95'
$url = "https://github.com/larpcity/larp/releases/download/v1.3.0/$archiveName"
$encoding = [Text.UTF8Encoding]::new($true)

if (Test-Path -LiteralPath $target) { throw 'Larp 文件夹已存在。请先用「选择 LARP…」连接完整安装。' }
$patchExe = Join-Path $PSScriptRoot 'larp.exe'
$controls = Join-Path $homeFolder 'controls.ini'
if (-not [IO.File]::Exists($patchExe) -or -not [IO.File]::Exists($controls)) {
    throw '懒人包缺少补丁或键鼠配置。请完整解压懒人启动器。'
}
if ((Get-FileHash -LiteralPath $patchExe).Hash -ne $patchExeHash) { throw '懒人包的 LARP 补丁校验失败。请重新下载懒人包。' }

$stage = Join-Path $homeFolder ('.larp-setup-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($stage)
try {
    if (-not $Archive) {
        foreach ($cached in (Join-Path $homeFolder $archiveName),(Join-Path (Join-Path $env:USERPROFILE 'Downloads') $archiveName)) {
            if ([IO.File]::Exists($cached) -and (Get-FileHash -LiteralPath $cached).Hash -eq $archiveHash) {
                $Archive = $cached
                break
            }
        }
    }
    if (-not $Archive) {
        Write-Output '正在下载官方 LARP FULL 包（约 127 MB）…'
        $Archive = Join-Path $stage $archiveName
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $url -UseBasicParsing -OutFile $Archive -TimeoutSec 900
    }
    Write-Output '正在校验官方安装包…'
    if ((Get-FileHash -LiteralPath $Archive).Hash -ne $archiveHash) { throw '官方安装包 SHA-256 校验失败。请重试。' }
    Write-Output '正在解压并安装启动组件…'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($Archive,$stage)
    $unpacked = Join-Path $stage 'Larp'
    $launch = Join-Path $unpacked 'bin\launch.ps1'
    $exe = Join-Path $unpacked 'bin\larp.exe'
    foreach ($component in $launch,$exe,(Join-Path $unpacked 'bin\D3D12\D3D12Core.dll'),(Join-Path $unpacked 'bin\dlss\nvngx_dlss.dll'),(Join-Path $unpacked 'options.ini')) {
        if (-not [IO.File]::Exists($component)) { throw "官方完整包缺少 $component" }
    }
    if ((Get-FileHash -LiteralPath $exe).Hash -ne $officialExeHash) { throw '解压的官方 LARP 程序校验失败。' }
    Copy-Item -LiteralPath $exe -Destination (Join-Path $unpacked 'bin\larp.official-before-numpad.exe')
    Copy-Item -LiteralPath $patchExe -Destination $exe -Force
    Copy-Item -LiteralPath $controls -Destination (Join-Path $unpacked 'controls.ini')
    $launchText = [IO.File]::ReadAllText($launch)
    $language = @'
$env:LARP_PROMPTS = 'keys'
$env:LARP_LANGUAGE = 'zh-CN'
$env:LARP_CONTROLS = 'mnk'
$env:LARP_CONTROLS_INI = Join-Path $here 'controls.ini'
'@
    if (-not $launchText.Contains('$env:LARP_PROMPTS = ''auto''')) { throw '官方启动脚本格式与预期不符。' }
    $launchText = $launchText.Replace('$env:LARP_PROMPTS = ''auto''', $language.TrimEnd([char]13,[char]10))
    [IO.File]::WriteAllText($launch,$launchText,$encoding)
    $options = Join-Path $unpacked 'options.ini'
    $ini = [IO.File]::ReadAllText($options)
    $rate = [regex]::new('(?m)^(\s*frame_rate\s*=\s*)\d+')
    if ($rate.IsMatch($ini)) { $ini = $rate.Replace($ini, '${1}30', 1) }
    else { $ini = $ini.TrimEnd([char]13,[char]10) + "`r`nframe_rate = 30`r`n" }
    [IO.File]::WriteAllText($options,$ini,$encoding)
    [IO.Directory]::Move($unpacked,$target)
    Write-Output 'LARP 安装完成。'
} finally {
    if ([IO.Directory]::Exists($stage)) {
        $resolved = (Get-Item -LiteralPath $stage).FullName
        if ($resolved -eq $stage -and (Split-Path -Parent $resolved) -eq $homeFolder -and
            (Split-Path -Leaf $resolved) -match '^\.larp-setup-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
