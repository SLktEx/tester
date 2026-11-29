# Exploratory VHDX hard-link test on a disposable hosted runner. No local store
# or task registration. Does not prove production ACL or normal-token access.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Base,[switch]$Apply)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or
   $env:GITHUB_RUN_ID -notmatch '^\d+$' -or $env:GITHUB_RUN_ATTEMPT -notmatch '^\d+$'){throw 'Ephemeral GitHub-hosted runner required'}
if([IO.Path]::GetFullPath($Base) -cne "C:\ArchBtrfs-Actions\$env:GITHUB_RUN_ID-$env:GITHUB_RUN_ATTEMPT"){throw 'Unexpected CI directory'}
$name="ArchBtrfs-Actions-$env:GITHUB_RUN_ID-$env:GITHUB_RUN_ATTEMPT"
Write-Host "Target: fresh alias-trial directory in $Base and $name; risk: attach a new VHDX copy and restart target; source/raw retained"
if(!$Apply){Write-Host 'DRY RUN';return}
. "$PSScriptRoot/../scripts/host.ps1"
. "$PSScriptRoot/../scripts/Native-Process.ps1"
$project=Split-Path $PSScriptRoot; $repo=Get-GuestPath $project
$labs=Join-Path $Base 'labs'; $evidence=Join-Path $Base 'evidence'
$state=Get-Content -Raw (Join-Path $labs "$name.json") | ConvertFrom-Json
Assert-ManagedRegistration $state $name (Join-Path $labs $name.Substring(10))
if(!(Test-Path -LiteralPath (Join-Path $evidence 'lifecycle-pass.txt'))){throw 'Earlier native phases must pass first'}
$who=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if(!$who.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Hosted administrator token required'}
if([IO.DriveInfo]::new('C:\').DriveFormat -ne 'NTFS'){throw 'NTFS required'}
$trial=Join-Path $Base 'alias-trial'
$userDirectory=Join-Path $trial 'user data Mobile Devices'
$movedDirectory=Join-Path $trial 'user data original'
$referenceDirectory=Join-Path $trial 'fixed reference'
$source=Join-Path $Base 'conversion/arch-data.vhdx'
$data=Join-Path $userDirectory 'arch-data.vhdx'
$movedData=Join-Path $movedDirectory 'arch-data.vhdx'
$reference=Join-Path $referenceDirectory 'arch-data.vhdx'
foreach($path in $source,$trial){Assert-PlainPath $path}
if(Test-Path -LiteralPath $trial){throw 'Trial destination occupied'}
function FileId([string]$Path){
    $result=Invoke-ArchNative -FilePath "$env:SystemRoot/System32/fsutil.exe" -ArgumentList @('file','queryfileid',$Path) -TimeoutSeconds 15
    $ids=[regex]::Matches($result.Output,'0x[0-9a-fA-F]+')
    if($ids.Count -ne 1){throw 'Cannot determine NTFS file identity'}
    return $ids[0].Value.ToLowerInvariant()
}
$script:LabNativeLog=Join-Path $evidence 'Hardlink.native.log'
Start-Transcript -LiteralPath (Join-Path $evidence 'Hardlink.transcript.log') | Out-Null
try {
    $fs=(Invoke-LabWsl -d $name -u root --cd / --exec findmnt -nro FSTYPE /).Trim()
    if($fs -ne 'ext4' -or (Test-Path -LiteralPath (Join-Path $labs "enable-$name"))){throw 'Disabled Debian rescue required'}
    Invoke-LabWsl -d $name -u root --cd / --exec bash -c 'set -eu; test -z "$(findmnt -rn -t btrfs)"; test -z "$(losetup -j /var/lib/archbtrfs/arch.img)"'
    $uuid=[IO.File]::ReadAllText((Join-Path $Base 'conversion/uuid')).Trim()
    Invoke-ArchNative -FilePath "$env:SystemRoot/System32/wsl.exe" -ArgumentList @('-d',$name,'-u','root','--cd','/','--exec','bash',"$repo/scripts/Find-ArchVhdxDevice.sh",$uuid) -AllowedExitCodes @(1) | Out-Null
    $sourceHash=(Get-FileHash -LiteralPath $source).Hash
    [IO.Directory]::CreateDirectory($userDirectory) | Out-Null
    [IO.Directory]::CreateDirectory($referenceDirectory) | Out-Null
    [IO.File]::Copy($source,$data,$false)
    if((Get-FileHash -LiteralPath $data).Hash -cne $sourceHash){throw 'VHDX copy mismatch'}
    New-Item -ItemType HardLink -Path $reference -Target $data | Out-Null
    $id=FileId $data
    if((FileId $reference) -cne $id){throw 'Reference is not the same file'}
    foreach($path in $userDirectory,$movedDirectory){
        if(![IO.Path]::GetFullPath($path).StartsWith([IO.Path]::GetFullPath($trial)+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Move escaped trial directory'}
        Assert-PlainPath $path
    }
    [IO.Directory]::Move($userDirectory,$movedDirectory)
    [IO.Directory]::CreateDirectory($userDirectory) | Out-Null
    [IO.File]::WriteAllText($data,'replacement-not-a-vhdx')
    if((FileId $reference) -cne $id -or (FileId $movedData) -cne $id -or (FileId $data) -ceq $id){throw 'File identity changed unexpectedly'}
    Write-Host 'PASS VHDX hard-link identity survives replacement of user parent/path'
    Invoke-LabWsl --mount $reference --vhd --bare
    Invoke-LabWsl -d $name -u root --cd / --exec bash "$repo/scripts/Find-ArchVhdxDevice.sh" $uuid
    & "$project/recovery/recover.ps1" -Action Arch -Name $name -Base $labs -Apply
    Invoke-LabWsl -d $name -u root --cd / --exec bash "$repo/tests/actions-root.sh" $state.Instance $repo
    & "$PSScriptRoot/session.ps1" -Name $name -Base $labs
    & "$project/recovery/recover.ps1" -Action Debian -Name $name -Base $labs -Apply
    Invoke-LabWsl --unmount $reference
    if((Get-FileHash -LiteralPath $source).Hash -cne $sourceHash){throw 'Original converted VHDX changed'}
    if([IO.File]::ReadAllText($data) -cne 'replacement-not-a-vhdx' -or (FileId $reference) -cne $id){throw 'Replacement/anchor identity changed'}
    Invoke-LabWsl -d $name -u root --cd / --exec sha256sum -c "$(Get-GuestPath (Join-Path $Base 'conversion'))/source.sha256"
    Write-Host 'PASS fixed hard-link VHDX attach, Arch root/systemd/new sessions/UNC, rescue/detach, original VHDX/raw preserved'
    [IO.File]::WriteAllText((Join-Path $evidence 'hardlink-pass.txt'),'PASS native hard-link VHDX attach after user-path replacement. Original converted VHDX/raw retained. Production ACL/task and normal Windows token NOT TESTED.')
}finally{Stop-Transcript | Out-Null}
