param([switch]$Check, [string]$LarpRoot, [string]$Preview)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$panelScript = $PSCommandPath
$panelHome = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$larpChoiceFile = Join-Path $panelHome 'larp-install-dir.txt'
$explicitRoot = [bool]$LarpRoot
if (-not $LarpRoot) { $LarpRoot = $panelHome }
$LarpRoot = [IO.Path]::GetFullPath($LarpRoot)
$gameFile = Join-Path $LarpRoot 'game-dir.txt'
$gameExeName = 'game_scarlett_master.exe'
$detectedGameHint = $null
function Resolve-GameDirectory([string]$Candidate) {
    if ([string]::IsNullOrWhiteSpace($Candidate)) { return }
    try {
        $path = $Candidate.Trim().Trim('"')
        if (-not [IO.Path]::IsPathRooted($path)) { return }
        $folder = [IO.Path]::GetFullPath($path)
        if ([IO.Path]::GetFileName($folder) -ieq $gameExeName) { $folder = [IO.Path]::GetDirectoryName($folder) }
        $exe = Join-Path $folder $gameExeName
        if (-not [IO.File]::Exists($exe)) { return }
        foreach ($archive in 'common.rpf','data.rpf') {
            $file = [IO.FileInfo]::new((Join-Path $folder $archive))
            if (-not $file.Exists -or $file.Length -le 0) { return }
        }
        $stream = [IO.File]::OpenRead($exe)
        try {
            if ($stream.Length -lt 70) { return }
            $reader = [IO.BinaryReader]::new($stream)
            if ($reader.ReadUInt16() -ne 0x5A4D) { return }
            $stream.Position = 60
            $header = $reader.ReadInt32()
            if ($header -lt 64 -or $header -gt ($stream.Length - 6)) { return }
            $stream.Position = $header
            if ($reader.ReadUInt32() -eq 0x4550 -and $reader.ReadUInt16() -eq 0x8664) { return $folder }
        } finally { $stream.Dispose() }
    } catch [System.IO.IOException] { }
      catch [System.UnauthorizedAccessException] { }
      catch [System.ArgumentException] { }
      catch [System.NotSupportedException] { }
}

function Get-SearchDirectories([string[]]$Roots, [int]$Depth, [int]$Limit) {
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $queue = [Collections.Generic.Queue[object]]::new()
    foreach ($root in $Roots) {
        if ($root -and [IO.Directory]::Exists($root) -and $seen.Add($root)) {
            $queue.Enqueue(@{ Path=$root; Depth=0 })
        }
    }
    for ($checked = 0; $queue.Count -and $checked -lt $Limit; $checked++) {
        $entry = $queue.Dequeue()
        $entry
        if ($entry.Depth -ge $Depth) { continue }
        foreach ($child in Get-ChildItem -LiteralPath $entry.Path -Directory -ErrorAction SilentlyContinue) {
            if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($child.Name -in 'cache','shaders','pipelines','logs','mods','.git','node_modules','Windows','Program Files','Program Files (x86)','ProgramData','Users','System Volume Information') { continue }
            if ($child.Name -match '^(?i)saves($|-)|^storage$|^temp$') { continue }
            if ($seen.Add($child.FullName)) {
                $queue.Enqueue(@{ Path=$child.FullName; Depth=($entry.Depth+1) })
            }
        }
    }
}

function Find-GamesUnder([string[]]$Roots, [int]$Depth, [int]$Limit) {
    $matchDepth = $Depth
    foreach ($entry in Get-SearchDirectories $Roots $Depth $Limit) {
        if ($entry.Depth -gt $matchDepth) { break }
        $match = Resolve-GameDirectory $entry.Path
        if ($match) { $match; $matchDepth = $entry.Depth }
    }
}

function Get-LibrarySearchRoots {
    [Environment]::GetFolderPath('DesktopDirectory')
    [Environment]::GetFolderPath('MyDocuments')
    Join-Path $env:USERPROFILE 'Downloads'
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -ne [IO.DriveType]::Fixed -or -not $drive.IsReady) { continue }
        $root = $drive.RootDirectory.FullName
        $root
        foreach ($folder in Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue) {
            if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($folder.Name -match '(?i)xbox|gta[ _.-]*(6|vi)|rockstar|americas|games?|downloads?|larp|darner|victory|游戏|下载|存档|启动器|备份') {
                $folder.FullName
            }
        }
    }
}

function Find-GameDirectory {
    if ([IO.File]::Exists($gameFile)) {
        $saved = Resolve-GameDirectory ([string](Get-Content -LiteralPath $gameFile -TotalCount 1))
        if ($saved) { return $saved }
    }
    $parent = Split-Path -Parent $LarpRoot
    foreach ($candidate in $LarpRoot,$parent) {
        $direct = Resolve-GameDirectory $candidate
        if ($direct) { return $direct }
    }
    if ($detectedGameHint) { return $detectedGameHint }
    $nearby = @(Find-GamesUnder @($LarpRoot,$parent) 2 180 | Select-Object -Unique)
    if ($nearby.Count) { return $nearby }
    Find-GamesUnder @(Get-LibrarySearchRoots) 6 1400 | Select-Object -Unique
}

function Resolve-LarpInstallation([string]$Candidate) {
    if ([string]::IsNullOrWhiteSpace($Candidate)) { return }
    try {
        $path = $Candidate.Trim().Trim('"')
        if (-not [IO.Path]::IsPathRooted($path)) { return }
        $folder = [IO.Path]::GetFullPath($path)
        if (-not ([IO.File]::Exists((Join-Path $folder 'bin\launch.ps1')) -and
                  [IO.File]::Exists((Join-Path $folder 'bin\larp.exe')) -and
                  [IO.File]::Exists((Join-Path $folder 'bin\D3D12\D3D12Core.dll')))) { return }
        $build = Join-Path $folder 'BUILD.txt'
        if (-not [IO.File]::Exists($build)) { return }
        $firstLine = [string](Get-Content -LiteralPath $build -TotalCount 1)
        if ($firstLine -match '^LarpCity\s+v1\.3\.0(?:\s|$)' -and $firstLine -match '\bNVIDIA\b') { return $folder }
    } catch [System.IO.IOException] { }
      catch [System.UnauthorizedAccessException] { }
      catch [System.ArgumentException] { }
      catch [System.NotSupportedException] { }
}

function Find-LarpInstallationsUnder([string[]]$Roots, [int]$Depth, [int]$Limit) {
    foreach ($entry in Get-SearchDirectories $Roots $Depth $Limit) { Resolve-LarpInstallation $entry.Path }
}

function Find-LarpInstallation([string]$GameHint) {
    $nearby = @($LarpRoot,(Split-Path -Parent $LarpRoot))
    if ($GameHint) { $nearby += @($GameHint,(Split-Path -Parent $GameHint)) }
    $results = @(Find-LarpInstallationsUnder $nearby 2 240 | Select-Object -Unique)
    if ($results.Count -eq 1) { return $results[0] }
    if ($results.Count -gt 1) { return }
    $results = @(Find-LarpInstallationsUnder @(Get-LibrarySearchRoots) 6 1400 | Select-Object -Unique)
    if ($results.Count -eq 1) { return $results[0] }
}

$installedLarp = $null
if (-not $explicitRoot -and [IO.File]::Exists($larpChoiceFile)) {
    $installedLarp = Resolve-LarpInstallation ([string](Get-Content -LiteralPath $larpChoiceFile -TotalCount 1))
}
if (-not $installedLarp) { $installedLarp = Resolve-LarpInstallation $LarpRoot }
if (-not $installedLarp) {
    $gameHints = @(Find-GameDirectory)
    if ($gameHints.Count -eq 1) { $detectedGameHint = $gameHints[0] }
    $installedLarp = Find-LarpInstallation $detectedGameHint
}
if ($installedLarp) {
    $LarpRoot = $installedLarp
    $gameFile = Join-Path $LarpRoot 'game-dir.txt'
}

$settings = Join-Path $LarpRoot 'data\7952987A\settings.ini'
$options = Join-Path $LarpRoot 'options.ini'
$modeFile = Join-Path $LarpRoot 'launcher-mode.txt'
$launch = Join-Path $LarpRoot 'bin\launch.ps1'
$controls = Join-Path $LarpRoot 'controls.ini'
$log = Join-Path $LarpRoot 'logs\play.log'
$saveProfile = Join-Path $LarpRoot 'data\7952987A'
$saves = Join-Path $saveProfile 'saves'
$windowsPowerShell = Join-Path $PSHOME 'powershell.exe'
$utf8 = [Text.UTF8Encoding]::new($false, $true)

[xml]$layout = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="LARP1.3.0懒人启动器" Width="916" Height="704" MinWidth="820" MinHeight="630"
        Background="#171A1D" Foreground="#F2F0EB" FontFamily="Microsoft YaHei UI" WindowStartupLocation="CenterScreen" UseLayoutRounding="True">
  <Window.Resources>
    <Style TargetType="TextBlock"><Setter Property="Foreground" Value="#F2F0EB"/></Style>
    <Style x:Key="Muted" TargetType="TextBlock"><Setter Property="Foreground" Value="#AEB7BB"/><Setter Property="FontSize" Value="12"/><Setter Property="TextWrapping" Value="Wrap"/></Style>
    <Style x:Key="Field" TargetType="StackPanel"><Setter Property="Margin" Value="0,0,16,17"/></Style>
    <Style TargetType="ComboBox">
      <Setter Property="Margin" Value="0,7,0,0"/><Setter Property="Height" Value="34"/><Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Padding" Value="9,0"/><Setter Property="FontSize" Value="13"/><Setter Property="Foreground" Value="#15201F"/>
      <Setter Property="Background" Value="#EDF1ED"/><Setter Property="BorderBrush" Value="#96A69B"/>
    </Style>
    <Style x:Key="Action" TargetType="Button">
      <Setter Property="Background" Value="#2C3335"/><Setter Property="Foreground" Value="#F2F0EB"/>
      <Setter Property="BorderBrush" Value="#414E4E"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Padding" Value="14,8"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="Surface" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Opacity" Value="0.82"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Surface" Property="BorderBrush" Value="#FFFFFF"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Surface" Property="Opacity" Value="0.45"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Foreground" Value="#AEB7BB"/><Setter Property="FontSize" Value="13"/><Setter Property="Padding" Value="13,9"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TabItem">
        <Border x:Name="Pill" Background="Transparent" Padding="{TemplateBinding Padding}" CornerRadius="7" Margin="0,0,4,0">
          <ContentPresenter ContentSource="Header"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Pill" Property="Background" Value="#303B3B"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="Pill" Property="Background" Value="#354743"/><Setter Property="Foreground" Value="#D3F9E7"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid Background="#171A1D">
    <Grid Margin="26,24,26,22">
      <Grid.RowDefinitions><RowDefinition Height="127"/><RowDefinition Height="*"/><RowDefinition Height="59"/></Grid.RowDefinitions>
      <Border Grid.Row="0" CornerRadius="13" BorderBrush="#45554F" BorderThickness="1" Margin="0,0,0,14">
        <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#263332"/><GradientStop Color="#25433D" Offset="1"/></LinearGradientBrush></Border.Background>
        <Grid Margin="21,12"><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="273"/></Grid.ColumnDefinitions>
          <StackPanel VerticalAlignment="Center">
            <TextBlock Text="LARP1.3.0懒人启动器" FontWeight="Bold" FontSize="27"/>
            <TextBlock x:Name="Version" Text="Windows NVIDIA · Series S" Foreground="#B5D5CA" FontSize="13" Margin="0,7,0,0"/>
          </StackPanel>
          <StackPanel Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
            <Button x:Name="SaveExit" Content="游戏存档并退出" Height="50" Margin="0,0,8,0" Style="{StaticResource Action}"/>
            <Button x:Name="Play" Content="一键启动" Width="152" Height="50" FontWeight="Bold" FontSize="18"
                    Style="{StaticResource Action}" Background="#A7E0C3" BorderBrush="#C0E9D4" Foreground="#142C23"/>
          </StackPanel>
        </Grid>
      </Border>
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="276"/></Grid.ColumnDefinitions>
        <Border Background="#202629" BorderBrush="#353E41" BorderThickness="1" CornerRadius="12" Margin="0,0,14,0" Padding="16,15,10,10">
          <TabControl Background="Transparent" BorderThickness="0" Padding="0" Margin="0">
            <TabItem Header="快速启动">
              <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
              <StackPanel Margin="0,24,17,0">
                <DockPanel Margin="0,0,0,14" LastChildFill="True">
                  <Button DockPanel.Dock="Right" x:Name="ChooseGame" Content="选择…" Style="{StaticResource Action}" Margin="6,0,0,0"/>
                  <Button DockPanel.Dock="Right" x:Name="DetectGame" Content="重新查找" Style="{StaticResource Action}" Margin="8,0,0,0"/>
                  <StackPanel VerticalAlignment="Center">
                    <TextBlock Text="游戏本体" FontSize="15" FontWeight="SemiBold"/>
                    <TextBlock x:Name="GamePathStatus" Text="正在查找…" Foreground="#AEB7BB" FontSize="12"
                               TextTrimming="CharacterEllipsis" Margin="0,4,0,0"/>
                  </StackPanel>
                </DockPanel>
                <DockPanel Margin="0,0,0,13" LastChildFill="True">
                  <Button DockPanel.Dock="Right" x:Name="DownloadLarp" Content="一键部署" Style="{StaticResource Action}" Margin="6,0,0,0"/>
                  <Button DockPanel.Dock="Right" x:Name="ChooseLarp" Content="选择 LARP…" Style="{StaticResource Action}" Margin="8,0,0,0"/>
                  <TextBlock x:Name="LarpInstallStatus" VerticalAlignment="Center" Style="{StaticResource Muted}"/>
                </DockPanel>
                <TextBlock Text="自动匹配画质" FontSize="24" FontWeight="Bold"/>
                <TextBlock Text="按显卡和内存容量搭配画质与流送设置，直接进入游戏。" Style="{StaticResource Muted}" FontSize="14" Margin="0,7,0,17"/>
                <CheckBox x:Name="UseAuto" IsChecked="True" Foreground="#D3F9E7" FontSize="14" Content="一键启动时使用自动搭配"/>
                <TextBlock Text="想自行调整，可在「画面」或「内存与显存」里修改并保存。" Style="{StaticResource Muted}" Margin="18,9,0,0"/>
                <Border Height="1" Background="#384446" Margin="0,17,0,12"/>
                <TextBlock Text="游戏存档" FontSize="17" FontWeight="SemiBold"/>
                <TextBlock x:Name="SaveStatus" Text="正在查找已有进度…" Style="{StaticResource Muted}" Margin="0,6,0,9"/>
                <UniformGrid Columns="3">
                  <Button x:Name="DetectSaves" Content="自动识别" Style="{StaticResource Action}" Margin="0,0,6,0"/>
                  <Button x:Name="AutoImportSave" Content="自动导入" Style="{StaticResource Action}" Margin="0,0,6,0"/>
                  <Button x:Name="ManualImportSave" Content="手动导入" Style="{StaticResource Action}"/>
                </UniformGrid>
                <TextBlock Text="F5 修改器    ·    F9 帧率    ·    F10 设置    ·    M 地图" Style="{StaticResource Muted}" Margin="0,14,0,0"/>
              </StackPanel>
              </ScrollViewer>
            </TabItem>
            <TabItem Header="画面">
              <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
                <StackPanel Margin="0,16,0,0">
                  <TextBlock Text="常用画质设置" FontSize="17" FontWeight="SemiBold" Margin="0,0,0,13"/>
                  <UniformGrid Columns="2">
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="输出分辨率"/><ComboBox x:Name="Resolution"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="超分辨率"/><ComboBox x:Name="Upscaler"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="超分档位"/><ComboBox x:Name="ScaleMode"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="帧生成倍率"/><ComboBox x:Name="FrameGen"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="帧生成方式"/><ComboBox x:Name="Generator"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="动态模糊"/><ComboBox x:Name="Blur"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}">
                      <TextBlock Text="基础帧率上限"/>
                      <ComboBox x:Name="BaseFrameRate" AutomationProperties.Name="基础帧率上限">
                        <ComboBoxItem Content="30 FPS（默认）" Tag="30"/><ComboBoxItem Content="40 FPS" Tag="40"/><ComboBoxItem Content="60 FPS" Tag="60"/>
                      </ComboBox>
                    </StackPanel>
                  </UniformGrid>
                  <TextBlock Text="基础帧率指游戏实际渲染的帧率。修改后下次启动生效。" Style="{StaticResource Muted}" Margin="0,0,15,7"/>
                </StackPanel>
              </ScrollViewer>
            </TabItem>
            <TabItem Header="内存与显存">
              <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
                <StackPanel Margin="0,16,0,0">
                  <UniformGrid Columns="2">
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="纹理细节"/><ComboBox x:Name="TextureDetail"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="纹理流送质量"/><ComboBox x:Name="TextureQuality"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="头发显存预算"/><ComboBox x:Name="HairBudget"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="CPU 可见显存（NVAPI）"/><ComboBox x:Name="CpuVisibleVram"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="图形管线常驻系统内存"/><ComboBox x:Name="KeepPipelines"/></StackPanel>
                    <StackPanel Style="{StaticResource Field}"><TextBlock Text="纹理和几何流送池（MB）"/>
                      <DockPanel Margin="0,7,0,0">
                        <Button x:Name="SaveBudget" DockPanel.Dock="Right" Content="保存" Style="{StaticResource Action}" Margin="6,0,0,0"/>
                        <TextBox x:Name="StreamBudget" Height="34" VerticalContentAlignment="Center" Padding="8,0" AutomationProperties.Name="流送池预算"/>
                      </DockPanel>
                    </StackPanel>
                  </UniformGrid>
                  <TextBlock Text="图形管线常驻建议用于至少 64 GB 内存的电脑。" Style="{StaticResource Muted}" Margin="0,0,16,8"/>
                </StackPanel>
              </ScrollViewer>
            </TabItem>
            <TabItem Header="文件与日志">
              <StackPanel Margin="0,17,15,0">
                <UniformGrid Columns="2">
                  <Button x:Name="OpenRoot" Content="启动器目录" Style="{StaticResource Action}" Margin="0,0,7,8"/>
                  <Button x:Name="OpenSaves" Content="存档目录" Style="{StaticResource Action}" Margin="0,0,0,8"/>
                  <Button x:Name="OpenControls" Content="键鼠配置" Style="{StaticResource Action}" Margin="0,0,7,0"/>
                  <Button x:Name="OpenLog" Content="最新游戏日志" Style="{StaticResource Action}"/>
                  <Button x:Name="ApplyShaderCache" Content="套用着色器缓存" Style="{StaticResource Action}" Margin="0,8,7,0"/>
                </UniformGrid>
                <TextBlock x:Name="LastVram" Style="{StaticResource Muted}" Margin="0,18,0,0"/>
                <TextBlock x:Name="LastWarmup" Style="{StaticResource Muted}" Margin="0,9,0,0"/>
              </StackPanel>
            </TabItem>
          </TabControl>
        </Border>
        <Border Grid.Column="1" Background="#202629" BorderBrush="#353E41" BorderThickness="1" CornerRadius="12" Padding="17,15">
          <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
            <StackPanel>
              <TextBlock Text="当前电脑" FontWeight="Bold" FontSize="19"/>
              <TextBlock x:Name="DetectedHardware" Style="{StaticResource Muted}" Text="正在检测电脑配置…" Margin="0,8,0,13"/>
              <TextBlock x:Name="Cap" Foreground="#A7E0C3" FontSize="12"/>
              <Border Height="1" Background="#384446" Margin="0,15,0,13"/>
              <TextBlock Text="硬件档位" FontSize="15" FontWeight="SemiBold"/>
              <Grid Margin="0,9,0,10">
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition/></Grid.ColumnDefinitions>
                <StackPanel Margin="0,0,5,0"><TextBlock Text="显存" Style="{StaticResource Muted}"/><ComboBox x:Name="PresetVram" AutomationProperties.Name="显存预设">
                  <ComboBoxItem Content="6 GB" Tag="6"/><ComboBoxItem Content="8 GB" Tag="8"/><ComboBoxItem Content="12 GB" Tag="12"/>
                  <ComboBoxItem Content="16 GB" Tag="16"/><ComboBoxItem Content="24 GB" Tag="24"/><ComboBoxItem Content="32 GB" Tag="32"/>
                </ComboBox></StackPanel>
                <StackPanel Grid.Column="1" Margin="5,0,0,0"><TextBlock Text="系统内存" Style="{StaticResource Muted}"/><ComboBox x:Name="PresetRam" AutomationProperties.Name="系统内存预设">
                  <ComboBoxItem Content="12 GB" Tag="12"/><ComboBoxItem Content="16 GB" Tag="16"/><ComboBoxItem Content="32 GB" Tag="32"/><ComboBoxItem Content="64 GB" Tag="64"/>
                </ComboBox></StackPanel>
              </Grid>
              <Button x:Name="ManualPreset" Content="填入所选档位" Style="{StaticResource Action}" Margin="0,0,0,7"/>
              <Button x:Name="AutoPreset" Content="重新检测电脑" Style="{StaticResource Action}"/>
            </StackPanel>
          </ScrollViewer>
        </Border>
      </Grid>
      <Grid Grid.Row="2" Margin="0,12,0,0">
        <StackPanel HorizontalAlignment="Right" Orientation="Horizontal">
          <Button x:Name="Reload" Content="重新读取" Style="{StaticResource Action}" Margin="0,0,8,0"/>
          <Button x:Name="Save" Content="保存手动设置" Style="{StaticResource Action}"/>
        </StackPanel>
        <TextBlock x:Name="Status" Margin="0,0,224,0" VerticalAlignment="Center" Style="{StaticResource Muted}"/>
      </Grid>
    </Grid>
  </Grid>
</Window>
'@

$reader = [Xml.XmlNodeReader]::new($layout)
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
$fields = [ordered]@{
    resolution = @{ Name='Resolution'; Choices=[ordered]@{ default='默认'; '3840x2160'='3840 × 2160'; '5120x1440'='5120 × 1440'; '3440x1440'='3440 × 1440'; '2560x1440'='2560 × 1440'; '1920x1080'='1920 × 1080'; '1664x936'='1664 × 936'; '1280x720'='1280 × 720' } }
    upscaler = @{ Name='Upscaler'; Choices=[ordered]@{ default='默认'; off='关闭'; dlss='NVIDIA DLSS'; fsr='AMD FSR'; dittosr='DittoSR' } }
    upscaler_mode = @{ Name='ScaleMode'; Choices=[ordered]@{ default='默认'; native='原生'; 'ultra quality'='超高质量'; quality='质量'; balanced='平衡'; performance='性能'; 'ultra performance'='超高性能' } }
    frame_generation = @{ Name='FrameGen'; Choices=[ordered]@{ default='默认'; off='关闭'; '2x'='2×'; '3x'='3×'; '4x'='4×'; '5x'='5×'; '6x'='6×' } }
    frame_generator = @{ Name='Generator'; Choices=[ordered]@{ default='默认'; dlss='NVIDIA DLSS'; fsr='AMD FSR'; mvfg='MVFG'; ditto='DittoSR' } }
    motion_blur = @{ Name='Blur'; Choices=[ordered]@{ default='默认'; off='关闭'; on='开启' } }
    texture_detail = @{ Name='TextureDetail'; Choices=[ordered]@{ default='默认'; full='完整'; '1 level down'='降低一级'; '2 levels down'='降低两级' } }
    texture_streaming_quality = @{ Name='TextureQuality'; Choices=[ordered]@{ default='默认'; low='低'; medium='中'; high='高'; ultra='极高' } }
    hair_gpu_memory_budget = @{ Name='HairBudget'; Choices=[ordered]@{ default='默认'; low='低'; medium='中'; high='高'; ultra='极高' } }
    nvapi_cvv = @{ Name='CpuVisibleVram'; Choices=[ordered]@{ default='默认'; off='关闭'; on='开启' } }
    keep_graphics_pipelines = @{ Name='KeepPipelines'; Choices=[ordered]@{ default='默认（关闭）'; off='关闭'; on='开启' } }
}
$status = $window.FindName('Status')
$saveButton = $window.FindName('Save')
$playButton = $window.FindName('Play')
$larpStatus = $window.FindName('LarpInstallStatus')
if ($installedLarp) {
    $larpStatus.Text = "LARP 环境：$((Split-Path -Leaf $installedLarp))"
    $larpStatus.ToolTip = $installedLarp
    $window.FindName('DownloadLarp').Visibility = 'Collapsed'
} else {
    $larpStatus.Text = '需要 LARP 1.3.0 运行环境。'
    $playButton.IsEnabled = $false
    foreach ($name in 'AutoImportSave','ManualImportSave','SaveExit') { $window.FindName($name).IsEnabled = $false }
}
$autoMode = $window.FindName('UseAuto')
$saveExitButton = $window.FindName('SaveExit')
if ([IO.File]::Exists($modeFile)) { $autoMode.IsChecked = [IO.File]::ReadAllText($modeFile).Trim() -ne 'manual' }
$budgetBox = $window.FindName('StreamBudget')
$frameRateBox = $window.FindName('BaseFrameRate')
$vramPreset = $window.FindName('PresetVram')
$ramPreset = $window.FindName('PresetRam')
$hardwareLine = $window.FindName('DetectedHardware')
$session = @{ Original = @{}; Loaded = $false; LaunchProcess = $null }
$saveWatch = @{ Process = $null; Baseline = @{}; Candidate = $null; Started = [datetime]::MinValue; Deadline = [datetime]::MinValue }
$saveTimer = [Windows.Threading.DispatcherTimer]::new()
$saveTimer.Interval = [TimeSpan]::FromSeconds(1)
$installTimer = [Windows.Threading.DispatcherTimer]::new()
$installTimer.Interval = [TimeSpan]::FromSeconds(1)
$setup = @{ Process=$null; Output=$null; Errors=$null }
$shaderCopy = @{ Process=$null; Output=$null; Errors=$null }
$shaderTimer = [Windows.Threading.DispatcherTimer]::new()
$shaderTimer.Interval = [TimeSpan]::FromSeconds(1)
$shaderButton = $window.FindName('ApplyShaderCache')
$shaderButton.IsEnabled = [bool]$installedLarp
$streamPresets = @{
    6  = @{12=1500; 16=1700; 32=2000; 64=2000}
    8  = @{12=2000; 16=2300; 32=2600; 64=2600}
    12 = @{12=2300; 16=3000; 32=3500; 64=3500}
    16 = @{12=2500; 16=3200; 32=3700; 64=3800}
    24 = @{12=2600; 16=3300; 32=3800; 64=3900}
    32 = @{12=2600; 16=3400; 32=3900; 64=3977}
}

function Get-IniValue($text, $key) {
    $matches = [regex]::Matches($text, '(?mi)^[ \t]*' + [regex]::Escape($key) + '[ \t]*=[ \t]*([^;#\r\n]*)')
    if ($matches.Count -eq 1) { return $matches[0].Groups[1].Value.Trim() }
}

function Write-DirectoryChoice([string]$File, [string]$Directory) {
    if ([IO.File]::Exists($File) -and
        ([string](Get-Content -LiteralPath $File -TotalCount 1)).Trim() -ceq $Directory) { return }
    $temp = $File + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($temp, $Directory + [Environment]::NewLine, [Text.UTF8Encoding]::new($true))
        if ([IO.File]::Exists($File)) { [IO.File]::Replace($temp,$File,"$File.panel.bak") }
        else { [IO.File]::Move($temp,$File) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Set-GameDirectory([string]$Directory) {
    Write-DirectoryChoice $gameFile $Directory
}

function Update-GameDirectory([switch]$ReadOnly) {
    $line = $window.FindName('GamePathStatus')
    $candidates = @(Find-GameDirectory)
    if ($candidates.Count -eq 1) {
        $session.GameDirectory = $candidates[0]
        if (-not $ReadOnly) { Set-GameDirectory $candidates[0] }
        $line.Text = "已找到 · $(Split-Path -Leaf $candidates[0])"
        $line.ToolTip = $candidates[0]
        return $candidates[0]
    }
    $session.GameDirectory = $null
    $line.ToolTip = $null
    $line.Text = if ($candidates.Count) { '找到多个游戏目录，请点「选择…」确认。' }
                 else { '暂未找到游戏，请点「选择…」定位。' }
}

function Select-GameDirectory {
    $selected = Select-PanelFolder '选择包含 game_scarlett_master.exe、common.rpf 和 data.rpf 的游戏文件夹'
    if (-not $selected) { return }
    $directory = Resolve-GameDirectory $selected
    if (-not $directory) { throw '这个文件夹没有通过游戏文件检查。请选择同时包含 game_scarlett_master.exe、common.rpf 和 data.rpf 的目录。' }
    Set-GameDirectory $directory
    [void](Update-GameDirectory)
    [void](Read-SaveStatus)
}

function Read-PictureSettings {
    foreach ($file in $launch, $settings, $controls) {
        if (-not [IO.File]::Exists($file)) { throw "找不到文件：$file" }
    }
    $text = $utf8.GetString([IO.File]::ReadAllBytes($settings)).TrimStart([char]0xFEFF)
    foreach ($key in $fields.Keys) {
        $field = $fields[$key]
        $box = $window.FindName($field.Name)
        $box.Items.Clear()
        $value = Get-IniValue $text $key
        if (-not $value) { throw "画质配置缺少有效的 $key 设置。" }
        $session.Original[$key] = $value
        foreach ($choice in $field.Choices.Keys) {
            $item = [Windows.Controls.ComboBoxItem]::new()
            $item.Content = $field.Choices[$choice]
            $item.Tag = $choice
            [void]$box.Items.Add($item)
            if ($choice -eq $value) { $box.SelectedItem = $item }
        }
        if ($box.SelectedIndex -lt 0) {
            $item = [Windows.Controls.ComboBoxItem]::new()
            $item.Content = $value
            $item.Tag = $value
            [void]$box.Items.Add($item)
            $box.SelectedItem = $item
        }
    }
    $session.Loaded = $true
    $status.Text = '已读取当前游戏设置。'
}

function Assert-GameClosed {
    if (Get-Process -Name larp -ErrorAction SilentlyContinue) { throw '游戏正在运行。请先退出游戏再保存，避免与 F10 同时写入。' }
}

function Write-PanelIni($path, $text) {
    $temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllBytes($temp, $utf8.GetBytes($text))
        [IO.File]::Replace($temp, $path, "$path.panel.bak")
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Read-ResourceSummary {
    $text = [IO.File]::ReadAllText($options)
    $session.FrameRate = Get-IniValue $text 'frame_rate'
    $cap = if ($session.FrameRate) { $session.FrameRate } else { '30' }
    Set-PanelChoice $frameRateBox $cap
    $window.FindName('Cap').Text = "基础帧率上限  $cap FPS"
    $session.StreamBudget = Get-IniValue $text 'stream_budget'
    if (-not $session.StreamBudget) { throw '找不到流送预算设置。' }
    $budgetBox.Text = $session.StreamBudget
    if (Test-Path -LiteralPath $log) {
        $warmup = $window.FindName('LastWarmup')
        $warmup.Text = ''
        $buildLine = Select-String -LiteralPath $log -SimpleMatch 'larp build v' | Select-Object -First 1
        $readyLine = Select-String -LiteralPath $log -SimpleMatch 'every queued one is made' | Select-Object -First 1
        $timePattern = '\d{4}-\d\d-\d\dT[\d:.]+Z'
        if ($buildLine -and $readyLine) {
            $started = [regex]::Match($buildLine.Line,$timePattern)
            $ready = [regex]::Match($readyLine.Line,$timePattern)
            if ($started.Success -and $ready.Success) {
                $elapsed = [datetimeoffset]::Parse($ready.Value) - [datetimeoffset]::Parse($started.Value)
                if ($elapsed.TotalSeconds -ge 0) {
                    $warmup.Text = ("上次管线准备耗时：{0} 分 {1:00} 秒" -f [math]::Floor($elapsed.TotalMinutes),$elapsed.Seconds)
                }
            }
        }
        $sample = Get-Content -LiteralPath $log -Tail 150 | Select-String -SimpleMatch "card's own in use" | Select-Object -Last 1
        if ($sample -and $sample.Line -match 'own in use ([0-9]+) MB of a budget of ([0-9]+) MB') {
            $window.FindName('LastVram').Text = "日志最后一笔专用显存`n$($Matches[1]) / $($Matches[2]) MB"
        }
    }
}

function Save-LaunchOptions([switch]$BudgetOnly) {
    $newValues = [ordered]@{ stream_budget = $budgetBox.Text.Trim().ToLowerInvariant() }
    $previous = @{ stream_budget = $session.StreamBudget; frame_rate = $session.FrameRate }
    if (-not $BudgetOnly) {
        $newValues['frame_rate'] = [string]$frameRateBox.SelectedItem.Tag
        if ($newValues['frame_rate'] -notin '30','40','60') { throw '请选择 30、40 或 60 FPS。' }
    }
    $changes = @($newValues.Keys | Where-Object { $newValues[$_] -cne $previous[$_] })
    if ($changes.Count -eq 0) { return $false }
    Assert-GameClosed
    $budget = $newValues['stream_budget']
    if ('stream_budget' -in $changes -and $budget -ne 'default' -and ($budget -notmatch '^[1-9][0-9]{0,3}$' -or [int]$budget -gt 3977)) {
        throw '流送池请输入 1–3977 MB，或输入 default 使用 Series S 默认值。'
    }
    $original = $utf8.GetString([IO.File]::ReadAllBytes($options))
    $updated = $original
    foreach ($key in $changes) {
        if ((Get-IniValue ($original.TrimStart([char]0xFEFF)) $key) -cne $previous[$key]) {
            throw '启动配置已在其他地方修改，请先点“重新读取”。'
        }
        $pattern = '(?mi)(^[ \t]*' + [regex]::Escape($key) + '[ \t]*=[ \t]*)[^;#\r\n]*?(?=[ \t]*(?:[;#]|\r?$))'
        $count = [regex]::Matches($updated,$pattern).Count
        if ($count -eq 1) { $updated = [regex]::Replace($updated,$pattern,('${1}' + $newValues[$key])); continue }
        if ($count -eq 0 -and $key -eq 'frame_rate') { $updated = $updated.TrimEnd([char]13,[char]10) + "`r`nframe_rate = $($newValues[$key])`r`n"; continue }
        throw "找不到唯一可更新的 $key 设置。"
    }
    $pendingCap = [string]$frameRateBox.SelectedItem.Tag
    Write-PanelIni $options $updated
    Read-ResourceSummary
    if ($BudgetOnly) { Set-PanelChoice $frameRateBox $pendingCap }
    return $true
}

function Save-PictureSettings {
    if (-not $session.Loaded) { throw '请先读取游戏设置。' }
    $original = $utf8.GetString([IO.File]::ReadAllBytes($settings))
    $updated = $original
    foreach ($key in $fields.Keys) {
        $value = [string]$window.FindName($fields[$key].Name).SelectedItem.Tag
        if ($value -ceq $session.Original[$key]) { continue }
        if ((Get-IniValue ($original.TrimStart([char]0xFEFF)) $key) -cne $session.Original[$key]) {
            throw '这项画质配置已被游戏修改。请点“重新读取”后再更改。'
        }
        $pattern = '(?mi)(^[ \t]*' + [regex]::Escape($key) + '[ \t]*=[ \t]*)[^;#\r\n]*?(?=[ \t]*(?:[;#]|\r?$))'
        $updated = [regex]::Replace($updated, $pattern, ('${1}' + $value))
    }
    if ($updated -ceq $original) { return $false }
    Assert-GameClosed
    Write-PanelIni $settings $updated
    Read-PictureSettings
    return $true
}

function Invoke-PanelAction([scriptblock]$action) {
    try { & $action } catch { $status.Text = $_.Exception.Message }
}

function Save-PanelMode([bool]$automatic) {
    $mode = if ($automatic) { 'automatic' } else { 'manual' }
    if (-not [IO.File]::Exists($modeFile) -or [IO.File]::ReadAllText($modeFile).Trim() -ne $mode) {
        [IO.File]::WriteAllText($modeFile, $mode)
    }
    $autoMode.IsChecked = $automatic
}

function Find-ThisLarpGame {
    $exe = [IO.Path]::GetFullPath((Join-Path $LarpRoot 'bin\larp.exe'))
    $matches = @(Get-Process -Name larp -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -eq $exe -and $_.MainWindowHandle -ne [IntPtr]::Zero
    })
    if ($matches.Count -ne 1) { throw '请先启动此目录的 LARP 游戏并进入自由活动。' }
    return $matches[0]
}

function Get-StorySaveVersions([string]$SaveDirectory, [switch]$ManualOnly) {
    $result = @{}
    if (-not [IO.Directory]::Exists($SaveDirectory)) { return $result }
    foreach ($manifest in Get-ChildItem -LiteralPath $SaveDirectory -Recurse -Depth 4 -File -Force -Filter manifest -ErrorAction SilentlyContinue) {
        $slot = $manifest.Directory.Parent.Name
        if ($slot -notmatch '^SARC[0-9]{4}~[0-9a-f]+$' -or $manifest.Directory.Name -notmatch '^v[0-9]+$') { continue }
        if ($ManualOnly -and $slot -notmatch '^SARC00(?:0[0-9]|1[0-4])~') { continue }
        try {
            $contents = [IO.File]::ReadAllText($manifest.FullName)
            if (-not $contents.Contains('Save Game Data') -or -not $contents.Contains('Save Game Header')) { continue }
            $body = Get-Item -LiteralPath (Join-Path $manifest.DirectoryName '0') -ErrorAction Stop
            $head = Get-Item -LiteralPath (Join-Path $manifest.DirectoryName '1') -ErrorAction Stop
            if ($body.Length -le 0 -or $head.Length -le 0) { continue }
            $result[$manifest.FullName] = [pscustomobject]@{
                Slot = ($slot -split '~',2)[0]
                Stamp = $manifest.LastWriteTimeUtc
                Signature = '{0}:{1}:{2}:{3}:{4}' -f $manifest.LastWriteTimeUtc.Ticks,$body.LastWriteTimeUtc.Ticks,$body.Length,$head.LastWriteTimeUtc.Ticks,$head.Length
            }
        } catch [System.IO.IOException] { continue }
          catch [System.UnauthorizedAccessException] { continue }
          catch [System.Management.Automation.ItemNotFoundException] { continue }
    }
    return $result
}

function Get-ManualSaveVersions {
    return (Get-StorySaveVersions $saves -ManualOnly)
}

function Get-SaveProfile([string]$ProfilePath, [string]$SaveDirectory) {
    if (-not $ProfilePath -or -not [IO.Directory]::Exists($ProfilePath)) { return }
    $standard = Join-Path $ProfilePath 'saves'
    if (-not $SaveDirectory) { $SaveDirectory = $standard }
    $versions = Get-StorySaveVersions $SaveDirectory
    if ($versions.Count -eq 0) { return }
    $latest = $versions.Values | Sort-Object Stamp -Descending | Select-Object -First 1
    $sourceStorage = if ($SaveDirectory -eq $standard) { Join-Path $ProfilePath 'storage' }
    return [pscustomobject]@{
        Path = [IO.Path]::GetFullPath($ProfilePath)
        SaveDirectory = [IO.Path]::GetFullPath($SaveDirectory)
        StorageDirectory = $sourceStorage
        Latest = $latest.Stamp
        Slots = @($versions.Values | Select-Object -ExpandProperty Slot -Unique).Count
    }
}

function Find-SaveProfiles {
    $roots = @($LarpRoot, (Split-Path -Parent $LarpRoot))
    if ($session.GameDirectory) {
        $roots += $session.GameDirectory
    } elseif ([IO.File]::Exists($gameFile)) {
        $gameFolder = ([string](Get-Content -LiteralPath $gameFile -TotalCount 1)).Trim()
        if ([IO.Directory]::Exists($gameFolder)) { $roots += $gameFolder }
    }
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    foreach ($launcher in 'larp','darner','victory','foxhound','AmericasLauncher','CNF') {
        $roots += Join-Path $local $launcher
    }
    foreach ($customRoot in $env:LARP_DATA_DIR,$env:DARNER_DATA_DIR,$env:DARNER_HOME) {
        if ($customRoot) { $roots += $customRoot }
    }
    $roots += @(Get-LibrarySearchRoots)
    Find-SaveProfilesUnder $roots 7 1500
}

function Find-SaveProfilesUnder([string[]]$Roots, [int]$Depth, [int]$Limit) {
    foreach ($entry in Get-SearchDirectories $Roots $Depth $Limit) {
        $leaf = Split-Path -Leaf $entry.Path
        if ($leaf -eq 'saves' -or $leaf -like 'saves-before-*') {
            Get-SaveProfile (Split-Path -Parent $entry.Path) $entry.Path
            continue
        }
        Get-SaveProfile $entry.Path
        if ($leaf -ne '7952987A' -and -not [IO.Directory]::Exists((Join-Path $entry.Path 'saves'))) { continue }
        foreach ($backup in Get-ChildItem -LiteralPath $entry.Path -Directory -Filter 'saves-before-*' -ErrorAction SilentlyContinue) {
            if (-not ($backup.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Get-SaveProfile $entry.Path $backup.FullName
            }
        }
    }
}

function Read-SaveStatus {
    $current = Get-SaveProfile $saveProfile
    $others = @(Find-SaveProfiles | Where-Object SaveDirectory -ne $saves | Sort-Object Latest -Descending)
    $date = 'yyyy-MM-dd HH:mm'
    if ($current) {
        $message = "当前有 $($current.Slots) 个存档，最近 $($current.Latest.ToLocalTime().ToString($date))。进游戏选「继续」。"
        if ($others.Count) { $message += " 另找到 $($others.Count) 份可导入的存档。" }
    } elseif ($others.Count) {
        $message = "找到旧存档，最近 $($others[0].Latest.ToLocalTime().ToString($date))。点「自动导入」即可接着玩。"
    } else {
        $message = '常用位置未发现可识别的存档。有旧存档时可点「手动导入」选择文件夹。'
    }
    $window.FindName('SaveStatus').Text = $message
    $window.FindName('AutoImportSave').IsEnabled = $installedLarp -and $others.Count -gt 0
    return $others
}

function Select-PanelFolder([string]$Description) {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = [Windows.Forms.FolderBrowserDialog]::new()
    $dialog.Description = $Description
    $dialog.ShowNewFolderButton = $false
    try {
        if ($dialog.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { return }
        return $dialog.SelectedPath
    } finally { $dialog.Dispose() }
}

function Open-LarpPanel([string]$Target) {
    if ($target -eq $installedLarp) { $status.Text = '已连接此 LARP 安装。'; return }
    Assert-GameClosed
    Write-DirectoryChoice $larpChoiceFile $target
    $arguments = '-NoProfile -STA -ExecutionPolicy Bypass -File "' + $panelScript + '" -LarpRoot "' + $target + '"'
    $start = [Diagnostics.ProcessStartInfo]::new($windowsPowerShell, $arguments)
    $start.WorkingDirectory = $panelHome
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $process = [Diagnostics.Process]::Start($start)
    if (-not $process) { throw '启动面板没有重新打开。' }
    $process.Dispose()
    $window.Close()
}

function Select-LarpInstallation {
    $folder = Select-PanelFolder '选择官方 FULL 包解压后的 Larp 文件夹'
    if (-not $folder) { return }
    $target = Resolve-LarpInstallation $folder
    if (-not $target) { $target = Resolve-LarpInstallation (Join-Path $folder 'Larp') }
    if (-not $target) { throw '未找到完整的 LARP 1.3.0 Windows NVIDIA 安装。请选择官方 FULL 包解压后的 Larp 文件夹。' }
    Open-LarpPanel $target
}

function Start-LarpSetup {
    if ($setup.Process) { return }
    $installer = Join-Path $PSScriptRoot 'setup-larp.ps1'
    if (-not [IO.File]::Exists($installer)) { throw '缺少部署脚本，请完整解压新版懒人包。' }
    Assert-GameClosed
    $setup.Output = Join-Path $panelHome 'larp-setup.log'
    $setup.Errors = Join-Path $panelHome 'larp-setup-error.log'
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $installer + '"'
    $setup.Process = Start-Process -FilePath $windowsPowerShell -ArgumentList $arguments -WorkingDirectory $panelHome -WindowStyle Hidden -PassThru -RedirectStandardOutput $setup.Output -RedirectStandardError $setup.Errors
    if (-not $setup.Process) { throw '无法启动 LARP 部署。' }
    $window.FindName('DownloadLarp').IsEnabled = $false
    $window.FindName('ChooseLarp').IsEnabled = $false
    $status.Text = '正在准备安装 LARP，请稍候…'
    $installTimer.Start()
}

function Start-ShaderCopy {
    if ($shaderCopy.Process) { return }
    Assert-GameClosed
    $folder = Select-PanelFolder '选择以前用过的 LARP 1.3.0 Windows NVIDIA 安装目录'
    if (-not $folder) { return }
    $source = Resolve-LarpInstallation $folder
    if (-not $source) { $source = Resolve-LarpInstallation (Join-Path $folder 'Larp') }
    if (-not $source) { throw '请选择包含相同版本 LARP 和着色器缓存的目录。' }
    if ($source -eq $installedLarp) { $status.Text = '当前 LARP 已在使用这份缓存，可以直接启动。'; return }
    $worker = Join-Path $PSScriptRoot 'cache-larp.ps1'
    if (-not [IO.File]::Exists($worker)) { throw '请完整解压懒人包，以使用缓存套用功能。' }
    $shaderCopy.Output = Join-Path $panelHome 'larp-cache-copy.log'
    $shaderCopy.Errors = Join-Path $panelHome 'larp-cache-copy-error.log'
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "'+$worker+'" -Source "'+$source+'" -Destination "'+$installedLarp+'"'
    $shaderCopy.Process = Start-Process -FilePath $windowsPowerShell -ArgumentList $arguments -WorkingDirectory $panelHome -WindowStyle Hidden -PassThru -RedirectStandardOutput $shaderCopy.Output -RedirectStandardError $shaderCopy.Errors
    $shaderButton.IsEnabled = $false
    $playButton.IsEnabled = $false
    $status.Text = '正在补齐同版着色器缓存…'
    $shaderTimer.Start()
}

function Update-ShaderCopy {
    if (-not $shaderCopy.Process.HasExited) { return }
    $shaderTimer.Stop()
    $code = $shaderCopy.Process.ExitCode
    $shaderCopy.Process.Dispose()
    $shaderCopy.Process = $null
    $shaderButton.IsEnabled = $true
    $playButton.IsEnabled = $true
    if ($code -eq 0) {
        $status.Text = Get-Content -LiteralPath $shaderCopy.Output -Encoding UTF8 -Tail 1
    } else {
        $status.Text = '未完成缓存套用。请确认两份 LARP 均为同版且游戏已退出。详情见 larp-cache-copy-error.log。'
    }
}

function Update-LarpSetup {
    if ([IO.File]::Exists($setup.Output)) {
        $progress = Get-Content -LiteralPath $setup.Output -Encoding UTF8 -Tail 1
        if ($progress) { $status.Text = $progress }
    }
    if (-not $setup.Process.HasExited) { return }
    $installTimer.Stop()
    $code = $setup.Process.ExitCode
    $setup.Process.Dispose()
    $setup.Process = $null
    $window.FindName('DownloadLarp').IsEnabled = $true
    $window.FindName('ChooseLarp').IsEnabled = $true
    $target = Resolve-LarpInstallation (Join-Path $panelHome 'Larp')
    if ($code -ne 0 -or -not $target) {
        $status.Text = '部署失败。请重试，或通过「选择 LARP…」连接已有安装。详情见 larp-setup-error.log。'
        return
    }
    $game = @(Find-GameDirectory)
    if ($game.Count -eq 1) { Write-DirectoryChoice (Join-Path $target 'game-dir.txt') $game[0] }
    Open-LarpPanel $target
}

function Select-SaveProfile {
    $folder = Select-PanelFolder '选择旧游戏、旧启动器或已解压的存档备份文件夹'
    if (-not $folder) { return }
    $profile = Find-SaveProfilesUnder @($folder) 7 1500 |
        Where-Object SaveDirectory -ne $saves | Sort-Object Latest -Descending | Select-Object -First 1
    if ($profile) { return $profile }
    if ((Get-SaveProfile $saveProfile) -and $folder -in $saves,$saveProfile,$LarpRoot) {
        throw '当前启动器已经有存档，进游戏选「继续」即可。'
    }
    throw '未识别到可导入的 Xbox 剧情存档。若备份在压缩包里，请先解压后再选文件夹。'
}

function Assert-SaveImportReady {
    if (($session.LaunchProcess -and -not $session.LaunchProcess.HasExited) -or
        (Get-Process -Name larp,darner,victory,foxhound,AmericasLauncher,game_scarlett_master -ErrorAction SilentlyContinue)) {
        throw '请先关闭正在运行的游戏，再导入存档。'
    }
}

function Copy-SaveTree([string]$Source, [string]$Target) {
    $directory = Get-Item -LiteralPath $Source -Force
    if ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw '存档文件夹含有链接，已停止导入。' }
    [void][IO.Directory]::CreateDirectory($Target)
    foreach ($entry in Get-ChildItem -LiteralPath $Source -Force) {
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw '存档文件夹含有链接，已停止导入。' }
        $destination = Join-Path $Target $entry.Name
        if ($entry.PSIsContainer) { Copy-SaveTree $entry.FullName $destination }
        else { [IO.File]::Copy($entry.FullName, $destination) }
    }
}

function Copy-SaveProfile($Source) {
    Assert-SaveImportReady
    $token = [guid]::NewGuid().ToString('N')
    $stage = Join-Path $saveProfile "import-$token"
    $backup = Join-Path $saveProfile ("backup-{0}-{1}" -f (Get-Date -Format 'yyyyMMdd-HHmmss'),$token.Substring(0,8))
    $folders = @('saves')
    Copy-SaveTree $Source.SaveDirectory (Join-Path $stage 'saves')
    if ($Source.StorageDirectory -and [IO.Directory]::Exists($Source.StorageDirectory)) {
        $folders += 'storage'
        Copy-SaveTree $Source.StorageDirectory (Join-Path $stage 'storage')
    }
    if (-not (Get-SaveProfile $stage)) { throw '复制后的存档校验失败，当前进度未改动。' }
    Assert-SaveImportReady
    $backedUp = @()
    $installed = @()
    try {
        foreach ($name in $folders) {
            $target = Join-Path $saveProfile $name
            if ([IO.Directory]::Exists($target)) {
                [void][IO.Directory]::CreateDirectory($backup)
                [IO.Directory]::Move($target, (Join-Path $backup $name))
                $backedUp += $name
            }
            [IO.Directory]::Move((Join-Path $stage $name), $target)
            $installed += $name
        }
    } catch {
        $failure = $_
        foreach ($name in $installed) {
            [IO.Directory]::Move((Join-Path $saveProfile $name), (Join-Path $stage $name))
        }
        foreach ($name in $backedUp) {
            [IO.Directory]::Move((Join-Path $backup $name), (Join-Path $saveProfile $name))
        }
        throw $failure
    }
    [IO.Directory]::Delete($stage)
    if ($backedUp.Count) { return $backup }
}

function Import-SaveProfile($Profile) {
    if (-not $Profile) { return }
    if ($Profile.SaveDirectory -eq $saves) { throw '这个存档已经在当前启动器中，进游戏选「继续」即可。' }
    Assert-SaveImportReady
    $message = "从以下位置导入 $($Profile.Slots) 个存档？`n$($Profile.SaveDirectory)`n`n最近保存 $($Profile.Latest.ToLocalTime().ToString('yyyy-MM-dd HH:mm'))。现有文件会先备份。"
    if ([Windows.MessageBox]::Show($window, $message, '导入游戏存档', 'YesNo', 'Question', 'No') -ne 'Yes') { return }
    $backup = Copy-SaveProfile $Profile
    [void](Read-SaveStatus)
    $status.Text = if ($backup) { '导入完成，旧进度已备份。启动游戏后选择「继续」。' }
                   else { '导入完成。启动游戏后选择「继续」。' }
}

function Reset-SaveWatch {
    $saveTimer.Stop()
    $saveWatch.Process = $null
    $saveWatch.Baseline = @{}
    $saveWatch.Candidate = $null
    $saveExitButton.Content = '游戏存档并退出'
}

function Request-GameWindowClose($game) {
    return $game.CloseMainWindow()
}

function Test-GameSaveProgress {
    $game = $saveWatch.Process
    $game.Refresh()
    if ($game.HasExited -or [datetime]::Now -gt $saveWatch.Deadline) {
        Reset-SaveWatch
        $status.Text = '已停止监测，未确认新的手动存档。'
        return
    }
    $current = Get-ManualSaveVersions
    $updated = foreach ($item in $current.GetEnumerator()) {
        $before = $saveWatch.Baseline[$item.Key]
        if ($item.Value.Stamp -ge $saveWatch.Started -and (-not $before -or $before.Signature -ne $item.Value.Signature)) { $item }
    }
    $latest = $updated | Sort-Object { $_.Value.Stamp } -Descending | Select-Object -First 1
    if (-not $latest) { $saveWatch.Candidate = $null; return }
    $version = $latest.Key + '|' + $latest.Value.Signature
    if ($version -ne $saveWatch.Candidate) { $saveWatch.Candidate = $version; return }
    Reset-SaveWatch
    if (Request-GameWindowClose $game) { $status.Text = "已确认手动存档 $($latest.Value.Slot) 写入，已请求正常退出游戏。" }
    else { $status.Text = "手动存档 $($latest.Value.Slot) 已写入，请从游戏窗口退出。" }
}

function Start-GameSaveWatch {
    if ($saveWatch.Process) { Reset-SaveWatch; $status.Text = '已取消存档退出监测。'; return }
    $game = Find-ThisLarpGame
    $answer = [Windows.MessageBox]::Show($window, "回到游戏，在自由活动时按 Esc，进入「游戏 → 保存游戏」，选一个存档槽。`n`n确认新的手动存档写入后，启动器会正常关闭游戏窗口。", '游戏存档并退出', 'OKCancel', 'Information')
    if ($answer -ne 'OK') { return }
    $saveWatch.Baseline = Get-ManualSaveVersions
    $saveWatch.Started = [datetime]::UtcNow
    $saveWatch.Process = $game
    $saveWatch.Deadline = [datetime]::Now.AddMinutes(3)
    $saveExitButton.Content = '取消退出监测'
    $status.Text = '等待手动存档写入。可切回游戏保存，或点“取消退出监测”。'
    $saveTimer.Start()
    try { [void](New-Object -ComObject WScript.Shell).AppActivate($game.Id) } catch { }
}

function Set-PanelChoice($box, $value) {
    foreach ($item in $box.Items) {
        if ($item.Tag -eq [string]$value) { $box.SelectedItem = $item; return }
    }
    throw "无法为 $($box.Name) 选择 $value。"
}

function Get-NvidiaHardware {
    $command = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
    if (-not $command) { throw '找不到 NVIDIA 显存检测工具，请手动选档。' }
    $info = [Diagnostics.ProcessStartInfo]::new($command.Source, '--query-gpu=name,memory.total --format=csv,noheader,nounits')
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.CreateNoWindow = $true
    $probe = [Diagnostics.Process]::Start($info)
    try {
        if (-not $probe.WaitForExit(3000)) { $probe.Kill(); throw '显存检测超时，请手动选档。' }
        if ($probe.ExitCode -ne 0) { throw '显存检测失败，请手动选档。' }
        $lines = @($probe.StandardOutput.ReadToEnd() -split '\r?\n' | Where-Object { $_.Trim() })
        if ($lines.Count -ne 1 -or $lines[0].Trim() -notmatch '^(.*),\s*(\d+)$') {
            throw '无法唯一确定游戏使用的显卡，请按其专用显存手动选档。'
        }
        return @{ Name=$Matches[1].Trim(); VramMiB=[int]$Matches[2] }
    } finally { $probe.Dispose() }
}

function Get-InstalledMemoryGiB {
    if (-not ('LarpHardwareMemory' -as [type])) {
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class LarpHardwareMemory {
    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool GetPhysicallyInstalledSystemMemory(out ulong memoryKiB);
}
'@
    }
    [uint64]$kib = 0
    if ([LarpHardwareMemory]::GetPhysicallyInstalledSystemMemory([ref]$kib) -and $kib -gt 0) { return ($kib / 1MB) }
    Add-Type -AssemblyName Microsoft.VisualBasic
    return ([Microsoft.VisualBasic.Devices.ComputerInfo]::new().TotalPhysicalMemory / 1GB)
}

function Get-HardwareTier([double]$VramMiB, [double]$RamGiB) {
    $gpu = if ($VramMiB -ge 31200) { 32 } elseif ($VramMiB -ge 23500) { 24 } elseif ($VramMiB -ge 15500) { 16 } elseif ($VramMiB -ge 11500) { 12 } elseif ($VramMiB -ge 7600) { 8 } elseif ($VramMiB -ge 5700) { 6 }
    $ram = if ($RamGiB -ge 61) { 64 } elseif ($RamGiB -ge 30) { 32 } elseif ($RamGiB -ge 15) { 16 } elseif ($RamGiB -ge 11) { 12 }
    if (-not $gpu -or -not $ram) { throw '检测到的容量低于面板的最低预设（6 GB 显存、12 GB 内存）。' }
    return @{ Vram=$gpu; Ram=$ram }
}

function Apply-HardwarePreset([int]$Vram, [int]$Ram) {
    if (-not $session.Loaded) { throw '请先读取游戏设置。' }
    if (-not $streamPresets.ContainsKey($Vram) -or -not $streamPresets[$Vram].ContainsKey($Ram)) { throw '请先选择显存和系统内存档位。' }
    $preset = @{
        resolution = if ($Vram -eq 6) { '1280x720' } elseif ($Vram -ge 12 -and $Ram -ge 16) { '2560x1440' } else { '1920x1080' }
        upscaler = 'dlss'; upscaler_mode = 'quality'
        texture_detail = if ($Vram -eq 6 -and $Ram -eq 12) { '2 levels down' } elseif ($Vram -lt 12 -or $Ram -eq 12) { '1 level down' } else { 'full' }
        texture_streaming_quality = if ($Vram -eq 6 -or $Ram -eq 12) { 'low' } elseif ($Vram -ge 12 -and $Ram -ge 32) { 'high' } else { 'medium' }
        keep_graphics_pipelines = 'off'
    }
    foreach ($key in $preset.Keys) { Set-PanelChoice ($window.FindName($fields[$key].Name)) $preset[$key] }
    $budgetBox.Text = [string]$streamPresets[$Vram][$Ram]
    $status.Text = "已填入 ${Vram} GB 显存 / ${Ram} GB 内存预设。确认后保存或启动。"
}

function Read-HardwareMatch {
    $gpu = Get-NvidiaHardware
    $ram = Get-InstalledMemoryGiB
    $cpu = [Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0','ProcessorNameString','')
    $cpuName = if ($cpu) { $cpu.Trim() -replace '\s{2,}', ' ' } else { 'CPU 型号不可用' }
    $hardwareLine.Text = ("{0}`n{1}`n显存 {2:N1} GiB · 内存 {3:N1} GiB" -f $cpuName, $gpu.Name, ($gpu.VramMiB / 1024), $ram)
    $tier = Get-HardwareTier $gpu.VramMiB $ram
    Set-PanelChoice $vramPreset $tier.Vram
    Set-PanelChoice $ramPreset $tier.Ram
    $session.HardwareTier = $tier
    $status.Text = "已匹配 $($tier.Vram) GB 显存 / $($tier.Ram) GB 内存。"
}

function Open-PanelPath($path, $description) {
    if (-not (Test-Path -LiteralPath $path)) { throw "暂时没有${description}。" }
    Invoke-Item -LiteralPath $path
}

$window.FindName('OpenRoot').Add_Click({ Invoke-PanelAction { Open-PanelPath $LarpRoot '启动器目录' } })
$window.FindName('OpenSaves').Add_Click({ Invoke-PanelAction { Open-PanelPath $saves '存档目录' } })
$window.FindName('OpenControls').Add_Click({ Invoke-PanelAction { Start-Process notepad.exe -ArgumentList ('"' + $controls + '"') } })
$window.FindName('OpenLog').Add_Click({ Invoke-PanelAction { Open-PanelPath $log '游戏日志' } })
$shaderButton.Add_Click({ Invoke-PanelAction { Start-ShaderCopy } })
$shaderTimer.Add_Tick({ Invoke-PanelAction { Update-ShaderCopy } })
$window.FindName('Reload').Add_Click({ Invoke-PanelAction { [void](Update-GameDirectory); [void](Read-SaveStatus); Read-PictureSettings; Read-ResourceSummary } })
$window.FindName('DetectGame').Add_Click({ Invoke-PanelAction { [void](Update-GameDirectory); [void](Read-SaveStatus) } })
$window.FindName('ChooseGame').Add_Click({ Invoke-PanelAction { Select-GameDirectory } })
$window.FindName('ChooseLarp').Add_Click({ Invoke-PanelAction { Select-LarpInstallation } })
$window.FindName('DownloadLarp').Add_Click({ Invoke-PanelAction { Start-LarpSetup } })
$installTimer.Add_Tick({ Invoke-PanelAction { Update-LarpSetup } })
$window.FindName('DetectSaves').Add_Click({ Invoke-PanelAction { [void](Read-SaveStatus) } })
$window.FindName('AutoImportSave').Add_Click({ Invoke-PanelAction {
    $latest = Read-SaveStatus | Select-Object -First 1
    if (-not $latest) { throw '没有找到可导入的旧存档，可使用「手动导入」。' }
    Import-SaveProfile $latest
} })
$window.FindName('ManualImportSave').Add_Click({ Invoke-PanelAction { Import-SaveProfile (Select-SaveProfile) } })
$window.FindName('AutoPreset').Add_Click({ Invoke-PanelAction { Read-HardwareMatch } })
$window.FindName('ManualPreset').Add_Click({ Invoke-PanelAction {
    Apply-HardwarePreset $vramPreset.SelectedItem.Tag $ramPreset.SelectedItem.Tag
    $autoMode.IsChecked = $false
} })
$window.FindName('SaveBudget').Add_Click({ Invoke-PanelAction {
    [void](Save-LaunchOptions -BudgetOnly)
    Save-PanelMode $false
    $status.Text = '流送池已保存。下次启动使用手动设置。'
} })
$saveButton.Add_Click({ Invoke-PanelAction {
    [void](Save-LaunchOptions)
    [void](Save-PictureSettings)
    Save-PanelMode $false
    $status.Text = '手动设置已保存，下次启动会使用这套设置。'
} })
$saveExitButton.Add_Click({ Invoke-PanelAction { Start-GameSaveWatch } })
$saveTimer.Add_Tick({
    try { Test-GameSaveProgress } catch { Reset-SaveWatch; $status.Text = $_.Exception.Message }
})
$window.Add_Closed({ $saveTimer.Stop(); $installTimer.Stop(); $shaderTimer.Stop() })
$playButton.Add_Click({ Invoke-PanelAction {
    if ($session.LaunchProcess -and -not $session.LaunchProcess.HasExited) { throw 'LARP 已经在启动或运行。' }
    Assert-GameClosed
    if (-not (Update-GameDirectory)) { throw '请先选定游戏本体，再点击一键启动。' }
    if (-not ([IO.File]::Exists($launch) -and [IO.File]::Exists((Join-Path $LarpRoot 'bin\larp.exe')))) {
        throw '找不到 LARP 启动程序。请把懒人启动器解压到 LARP 安装目录。'
    }
    $automatic = [bool]$autoMode.IsChecked
    $applied = $false
    if (-not $session.Loaded -and [IO.File]::Exists($settings)) { Read-PictureSettings }
    if ($automatic -and $session.Loaded -and $session.HardwareTier) {
        Apply-HardwarePreset $session.HardwareTier.Vram $session.HardwareTier.Ram
        $applied = $true
    }
    if ([IO.File]::Exists($options)) { [void](Save-LaunchOptions) }
    if ($session.Loaded) { [void](Save-PictureSettings) }
    Save-PanelMode $automatic
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $launch + '" -SeriesS'
    $start = [Diagnostics.ProcessStartInfo]::new($windowsPowerShell, $arguments)
    $start.WorkingDirectory = $LarpRoot
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $session.LaunchProcess = [Diagnostics.Process]::Start($start)
    if (-not $session.Loaded) { $status.Text = '已启动游戏。首次生成设置后，可在面板调整画质。' }
    elseif ($applied) { $status.Text = '已按本机硬件自动匹配并启动游戏。' }
    elseif ($automatic) { $status.Text = '硬件匹配暂不可用，已使用当前配置启动。' }
    else { $status.Text = '已使用手动设置启动游戏。' }
} })

$buildFile = Join-Path $LarpRoot 'BUILD.txt'
if (Test-Path -LiteralPath $buildFile) {
    $build = Get-Content -LiteralPath $buildFile -TotalCount 1
    if ($build -match 'v([0-9]+(?:\.[0-9]+){2}(?:-[a-z]+\.[0-9]+)?)') { $window.FindName('Version').Text = "v$($Matches[1])  ·  Windows NVIDIA  ·  Series S" }
}
if ($Check) {
    Write-Output "larp_root=$installedLarp"
    $detected = Update-GameDirectory -ReadOnly
    Write-Output "game_dir=$detected"
    [void](Read-SaveStatus)
    Write-Output $window.FindName('SaveStatus').Text
    if ($installedLarp -and [IO.File]::Exists($settings)) { Read-PictureSettings }
    if ($installedLarp -and [IO.File]::Exists($options)) { Read-ResourceSummary }
    Read-HardwareMatch
    foreach ($key in $fields.Keys) { Write-Output "$key=$($session.Original[$key])" }
    Write-Output "stream_budget=$($session.StreamBudget)"
    Write-Output "frame_rate=$($frameRateBox.SelectedItem.Tag)"
    Write-Output $hardwareLine.Text
    if ($Preview) {
        $window.ShowInTaskbar = $false
        $window.WindowStyle = 'None'
        $window.Show()
        $window.UpdateLayout()
        $visual = $window.Content
        $image = [Windows.Media.Imaging.RenderTargetBitmap]::new([int]$visual.ActualWidth, [int]$visual.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
        $image.Render($visual)
        $png = [Windows.Media.Imaging.PngBitmapEncoder]::new()
        $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($image))
        $stream = [IO.File]::Create($Preview)
        try { $png.Save($stream) } finally { $stream.Dispose(); $window.Close() }
    }
    return
}
if ($installedLarp) {
    Invoke-PanelAction { Read-ResourceSummary; if ([IO.File]::Exists($settings)) { Read-PictureSettings } }
}
$window.Add_ContentRendered({
    if ($session.DetectionStarted) { return }
    $session.DetectionStarted = $true
    if ($installedLarp -and $installedLarp -ne $panelHome) {
        Invoke-PanelAction { Write-DirectoryChoice $larpChoiceFile $installedLarp }
    }
    Invoke-PanelAction { [void](Update-GameDirectory) }
    Invoke-PanelAction { [void](Read-SaveStatus) }
    try { Read-HardwareMatch } catch { $hardwareLine.Text = $_.Exception.Message }
})
[void]$window.ShowDialog()
