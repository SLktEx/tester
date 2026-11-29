# Native NTFS experiment with newly-created tiny files; no VHDX, WSL, or ACL changes.
[CmdletBinding()]
param([switch]$Apply)
$ErrorActionPreference='Stop'
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('archbtrfs-links-'+[guid]::NewGuid())
Write-Host 'Target: new temporary test directory; risk: tiny test files and hard link; cleanup: only created files and empty directories'
if(!$Apply){Write-Host 'DRY RUN';return}
$disk=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($scratch))
if($disk.DriveFormat -ne 'NTFS'){throw 'NTFS required for this experiment'}
$dataDir=Join-Path $scratch 'user-data'
$movedDir=Join-Path $scratch 'user-data-moved'
$anchorDir=Join-Path $scratch 'anchor'
$data=Join-Path $dataDir 'sample.bin'
$movedData=Join-Path $movedDir 'sample.bin'
$anchor=Join-Path $anchorDir 'sample.bin'
try {
    [IO.Directory]::CreateDirectory($dataDir) | Out-Null
    [IO.Directory]::CreateDirectory($anchorDir) | Out-Null
    [IO.File]::WriteAllText($data,'baseline')
    New-Item -ItemType HardLink -Path $anchor -Target $data | Out-Null
    [IO.File]::WriteAllText($data,'shared-change')
    if([IO.File]::ReadAllText($anchor) -cne 'shared-change'){throw 'Not a shared file'}
    Write-Host 'PASS native hard link shares file contents'
    # Verify both resolved paths before moving this newly-created directory.
    foreach($path in $dataDir,$movedDir){
        if(![IO.Path]::GetFullPath($path).StartsWith([IO.Path]::GetFullPath($scratch)+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Move escaped scratch directory'}
    }
    if((Get-Item -LiteralPath $dataDir).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected reparse point'}
    [IO.Directory]::Move($dataDir,$movedDir)
    [IO.Directory]::CreateDirectory($dataDir) | Out-Null
    [IO.File]::WriteAllText($data,'replacement')
    if([IO.File]::ReadAllText($anchor) -cne 'shared-change' -or [IO.File]::ReadAllText($data) -cne 'replacement'){throw 'Anchor followed replaced user path'}
    [IO.File]::WriteAllText($movedData,'original-through-other-name')
    if([IO.File]::ReadAllText($anchor) -cne 'original-through-other-name'){throw 'Anchor no longer references original file'}
    Write-Host 'PASS replacing user parent/path does not redirect hard-link anchor'
    Write-Host 'NOT TESTED here: protected ACL enforcement, VHDX attachment, scheduled task'
} finally {
    foreach($path in $data,$movedData,$anchor){if(Test-Path -LiteralPath $path){[IO.File]::Delete($path)}}
    foreach($path in $dataDir,$movedDir,$anchorDir,$scratch){if(Test-Path -LiteralPath $path){[IO.Directory]::Delete($path,$false)}}
}
