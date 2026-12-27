$ErrorActionPreference = "Continue"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$AssetsDir = Resolve-Path (Join-Path $ScriptDir "..\..\Assets\Scene1")
$TempDir = Join-Path $ScriptDir "temp"
New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

$bg = Join-Path $AssetsDir "scene1_bg_village_entrance_evening.jpg"
$s2 = Join-Path $AssetsDir "scene1_shot2_worried_father.jpg"
$s3 = Join-Path $AssetsDir "scene1_shot3_villager_approaches.jpg"
$s4 = Join-Path $AssetsDir "scene1_shot4_fathers_explanation.jpg"
$s7 = Join-Path $AssetsDir "scene1_shot7_closing_shot.jpg"

# Helper to render a single shot with zoompan (1920x1080 @ 30fps)
function Render-Shot($InputImg, $OutMp4, $DurationSec, $ZoomExpr, $XExpr, $YExpr, $ExtraFilter = "") {
    $Frames = $DurationSec * 30
    $vf = "scale=3840:2160,zoompan=z='$ZoomExpr':x='$XExpr':y='$YExpr':d=${Frames}:s=1920x1080:fps=30"
    if ($ExtraFilter -ne "") {
        $vf = "$vf,$ExtraFilter"
    }
    $vf = "$vf,format=yuv420p"
    & ffmpeg -y -loop 1 -i $InputImg -vf $vf -t $DurationSec -c:v libx264 -preset medium -crf 20 $OutMp4 2>$null
    if ($LASTEXITCODE -ne 0) { throw "FFmpeg failed rendering $OutMp4" }
}

Write-Host "Rendering Shot 1 (Establishing)..."
Render-Shot $bg (Join-Path $TempDir "shot1.mp4") 4 "1+0.08*on/120" "iw/2-(iw/zoom/2)" "ih/2-(ih/zoom/2)"

Write-Host "Rendering Shot 2 (Worried Father)..."
Render-Shot $s2 (Join-Path $TempDir "shot2.mp4") 4 "1.05+0.08*on/120" "iw*0.58-(iw/zoom/2)" "ih*0.42-(ih/zoom/2)"

Write-Host "Rendering Shot 3 (Villager approaches)..."
Render-Shot $s3 (Join-Path $TempDir "shot3.mp4") 5 "1+0.06*on/150" "iw/2-(iw/zoom/2)" "ih*0.45-(ih/zoom/2)"

Write-Host "Rendering Shot 4 (Father's explanation - tight crop on Shot 3)..."
Render-Shot $s3 (Join-Path $TempDir "shot4.mp4") 6 "1.35+0.08*on/180" "iw*0.38-(iw/zoom/2)" "ih*0.36-(ih/zoom/2)"

Write-Host "Rendering Shot 5 (Villagers whisper - temp crop M4 & F4 from Shot 7)..."
Render-Shot $s7 (Join-Path $TempDir "shot5.mp4") 5 "2.4+0.12*on/150" "iw*0.33-(iw/zoom/2)" "ih*0.55-(ih/zoom/2)"

Write-Host "Rendering Shot 6 (Father's reaction - close crop on Shot 4)..."
Render-Shot $s4 (Join-Path $TempDir "shot6.mp4") 4 "1.75+0.12*on/120" "iw*0.68-(iw/zoom/2)" "ih*0.36-(ih/zoom/2)"

Write-Host "Rendering Shot 7 (Closing shot - pullback & dusk grade)..."
Render-Shot $s7 (Join-Path $TempDir "shot7.mp4") 5 "1.12-0.12*on/150" "iw/2-(iw/zoom/2)" "ih/2-(ih/zoom/2)" "eq=brightness=-0.05:saturation=0.88,fade=t=out:st=4.2:d=0.8"

# Concatenate video shots
$ConcatList = Join-Path $TempDir "concat.txt"
@(
    "file 'shot1.mp4'"
    "file 'shot2.mp4'"
    "file 'shot3.mp4'"
    "file 'shot4.mp4'"
    "file 'shot5.mp4'"
    "file 'shot6.mp4'"
    "file 'shot7.mp4'"
) | Set-Content -Path $ConcatList -Encoding ASCII

$VideoOnly = Join-Path $TempDir "video_only.mp4"
& ffmpeg -y -f concat -safe 0 -i $ConcatList -c copy $VideoOnly 2>$null
if ($LASTEXITCODE -ne 0) { throw "FFmpeg concat failed" }

# Synthesize 33s audio bed:
# - Soft evening ambience (filtered pink noise)
# - Subtle rising suspense drone starting around 19s (Shots 5-7)
$AudioBed = Join-Path $TempDir "audio_bed.wav"
& ffmpeg -y `
    -f lavfi -i "anoisesrc=d=33:c=pink:r=44100:a=0.03" `
    -f lavfi -i "sine=f=65:d=33:r=44100" `
    -filter_complex "[0:a]lowpass=f=600,volume=0.35[amb];[1:a]lowpass=f=180,volume=0.15,afade=t=in:st=19:d=10[drone];[amb][drone]amix=inputs=2:duration=first,afade=t=in:st=0:d=1.5,afade=t=out:st=31.5:d=1.5[outa]" `
    -map "[outa]" $AudioBed 2>$null
if ($LASTEXITCODE -ne 0) { throw "FFmpeg audio synthesis failed" }

# Mux video + audio into final preview
$OutPreview = Join-Path $ScriptDir "scene1_animatic_preview.mp4"
& ffmpeg -y -i $VideoOnly -i $AudioBed -c:v copy -c:a aac -b:a 192k -shortest $OutPreview 2>$null
if ($LASTEXITCODE -ne 0) { throw "FFmpeg mux failed" }

Write-Host "Done! Preview saved to: $OutPreview"
