# The application icon: the assembly dome. One hand-pixelled 16x16 grid, scaled by whole pixels to every
# size; 24 is the 16 centred on a clear 24 so no pixel is resampled.
# Writes assets/icon/ardenia.png (256) and assets/icon/ardenia.ico (PNG
# entries 16, 24, 32, 48, 64, 128, 256). Run from the godot folder:
#   powershell -File tools/make_icon.ps1
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = "Stop"
$out = Join-Path $PSScriptRoot "..\assets\icon"
New-Item -ItemType Directory -Force $out | Out-Null

$pal = [System.Collections.Generic.Dictionary[char, System.Drawing.Color]]::new()
$pal['k'] = [System.Drawing.Color]::FromArgb(255, 14, 12, 18)    # frame
$pal['n'] = [System.Drawing.Color]::FromArgb(255, 22, 30, 44)    # night
$pal['g'] = [System.Drawing.Color]::FromArgb(255, 224, 176, 64)  # gold
$pal['G'] = [System.Drawing.Color]::FromArgb(255, 150, 108, 40)  # gold shade
$pal['r'] = [System.Drawing.Color]::FromArgb(255, 176, 40, 44)   # flag
$pal['w'] = [System.Drawing.Color]::FromArgb(255, 232, 226, 210) # stone
$pal['s'] = [System.Drawing.Color]::FromArgb(255, 160, 152, 140) # stone shade
$grid = @(
	'kkkkkkkkkkkkkkkk',
	'knnnnnnggnnnnnnk',
	'knnnnnnrrnnnnnnk',
	'knnnnnnggnnnnnnk',
	'knnnnngwwgnnnnnk',
	'knnnngwwwwgnnnnk',
	'knnngwwwwwwgnnnk',
	'knnGGGGGGGGGGnnk',
	'knnwswswswswsnnk',
	'knnwswswswswsnnk',
	'knnwswswswswsnnk',
	'knnwswswswswsnnk',
	'knGGGGGGGGGGGGnk',
	'kggggggggggggggk',
	'knnnnnnnnnnnnnnk',
	'kkkkkkkkkkkkkkkk')

function New-IconPng([int]$size) {
	$scale = [math]::Max(1, [math]::Floor($size / 16))
	$pad = [int](($size - 16 * $scale) / 2)
	$bmp = New-Object System.Drawing.Bitmap $size, $size
	for ($y = 0; $y -lt 16; $y++) { for ($x = 0; $x -lt 16; $x++) {
		$c = $pal[$grid[$y][$x]]
		for ($dy = 0; $dy -lt $scale; $dy++) { for ($dx = 0; $dx -lt $scale; $dx++) {
			$bmp.SetPixel($pad + $x * $scale + $dx, $pad + $y * $scale + $dy, $c) } } } }
	$ms = New-Object System.IO.MemoryStream
	$bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
	$bmp.Dispose()
	return ,$ms.ToArray()
}

$sizes = 16, 24, 32, 48, 64, 128, 256
$pngs = @{}
foreach ($s in $sizes) { $pngs[$s] = New-IconPng $s }
[System.IO.File]::WriteAllBytes((Join-Path $out "ardenia.png"), $pngs[256])

$ico = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $ico
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
foreach ($s in $sizes) {
	$dim = if ($s -ge 256) { 0 } else { $s }
	$w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
	$w.Write([uint16]1); $w.Write([uint16]32)
	$w.Write([uint32]$pngs[$s].Length); $w.Write([uint32]$offset)
	$offset += $pngs[$s].Length
}
foreach ($s in $sizes) { $w.Write($pngs[$s]) }
$w.Flush()
[System.IO.File]::WriteAllBytes((Join-Path $out "ardenia.ico"), $ico.ToArray())
"icon: $($sizes -join ', ') -> $out"
