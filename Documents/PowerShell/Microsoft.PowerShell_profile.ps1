Invoke-Expression (&starship init powershell)

Import-Module posh-git

atuin init powershell | Out-String | Invoke-Expression

Register-ArgumentCompleter -Native -CommandName dotnet -ScriptBlock {
    param($commandName, $wordToComplete, $cursorPosition)
        dotnet complete --position $cursorPosition "$wordToComplete" | ForEach-Object {
           [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
}

if ($host.Name -eq 'ConsoleHost')
{
    Import-Module PSReadLine

    Set-PSReadlineKeyHandler -Chord Tab -Function MenuComplete
}

$fdCommand = Get-Command -Name fd.exe, fd, fdfind -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($fdCommand) {
    function FdWithMyArguments {
        & $fdCommand --type file --hidden --no-ignore-vcs $args
    }

    Set-Alias -Name fd -Value FdWithMyArguments

    $fdCompletion = & $fdCommand --gen-completions powershell
    if ($LASTEXITCODE -eq 0 -and $fdCompletion) {
        Invoke-Expression ($fdCompletion -join "`n")
    } else {
        Write-Warning "fd completion generation failed with exit code $LASTEXITCODE"
    }
} else {
    Write-Warning "fd was not found; skipping fd alias and completion setup."
}

function TaskWarriorInWsl {
    wsl task $args
}

Set-Alias -Name task -Value TaskWarriorInWsl

function IsBuildyProcess {
    param([System.Diagnostics.Process] $process)

    $processName = $process.Name

    if ($processName -match "(MSBuild|VBCSCompiler|vsjitdebugger|mspdbsrv)") {
        return $true
    }

    # is it a dotnet msbuild or vbcscompiler process, or a test runner?
    if ($processName -eq "dotnet") {
        $commandLine = $process.CommandLine
        if ($commandLine -match "MSBuild|VBCSCompiler|xunit") {
            return $true
        }
    }
}

function Stop-BuildyProcesses {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($PSCmdlet.ShouldProcess($(Get-Command "dotnet"), "build-server shutdown")) {
        dotnet.exe build-server shutdown
    }

    $processes = Get-Process | Where-Object { IsBuildyProcess $_ }

    if ($null -ne $processes) {
        Stop-Process -InputObject $processes -Force -Verbose -WhatIf:$WhatIfPreference
    }
}

Set-Alias -name kill -value Stop-BuildyProcesses

function Get-LatestDotNetSdkVersion {
    <#
    .SYNOPSIS
    Gets the latest daily SDK version for a specific .NET channel.
    
    .EXAMPLE
    Get-DotNetSdkVersion -Channel 10.0.3xx
    #>
    param (
        [Parameter(Mandatory = $true, HelpMessage = "The .NET channel/feature band (e.g. 10.0.3xx)")]
        [ArgumentCompletions('10.0.1xx', '10.0.3xx', '11.0.1xx', '11.0.1xx-preview.2')]
        [string]$Channel
    )

    $response = Invoke-RestMethod "https://aka.ms/dotnet/$Channel/daily/productCommit-win-x64.txt"

    if ($response -match 'sdk_version="([^"]+)"') {
        $Matches[1]
    } else {
        Write-Warning "Could not find sdk_version for channel '$Channel'"
    }
}

function New-Repro {
    [CmdletBinding()]
    param (
        [parameter(Position = 0)]
        [String]
        $nameOrUrl
    )

    $ErrorActionPreference = "Stop"

    $reproRoot = $env:LOCAL_REPRO_FOLDER
    if ([string]::IsNullOrEmpty($reproRoot)) {
        $reproRoot = "s:\repro"
    }

    if ($nameOrUrl.StartsWith("https://github.com/")) {
        $relativeFolder = $nameOrUrl.Substring("https://github.com/".Length)
    }

    if (($nameOrUrl -match '^https://(?<org>\w+)\.visualstudio\.com/(?:DefaultCollection/)?(?<project>[^/]+)/_workitems/(?:edit/)?(?<number>\d+)(?:\?.*)?') -or
        ($nameOrUrl -match '^https://dev\.azure\.com/(?<org>[^/]+)/(?<project>[^/]+)/_workitems/(?:edit/)?(?<number>\d+)(?:\?.*)?')) {
        $relativeFolder = [IO.Path]::Combine( $Matches.org, $Matches.project, $Matches.number )
    }

    Write-Host $relativeFolder

    $fullPath = Join-Path -path $reproRoot -ChildPath $relativeFolder

    Write-Host $fullPath

    if (Test-Path -PathType Container -Path $fullPath) {
        Write-Error "Folder $fullPath already exists"
    }

    New-Item -ItemType Directory -Path $fullPath

    Push-Location -Path $fullPath

    git.exe init .

    dotnet new gitignore

    git.exe add (Join-Path $fullPath ".gitignore")

    git.exe commit --message="Initializing repro for $nameOrUrl"

    Write-Host "Repro folder created at $fullPath"

    &"$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin\code.cmd" $fullPath
}

Set-Alias -name repro -value New-Repro

function ToggleMSBuildDebug {
    if ($env:MSBUILDDEBUGONSTART -eq 1) {
        $env:MSBUILDDEBUGONSTART = $null
    }
    else {
        $env:MSBUILDDEBUGONSTART = 1
    }
}

Set-Alias -name msbd -Value ToggleMSBuildDebug

$tryRsPath = "$env:APPDATA\try-rs\try-rs.ps1"
if (Test-Path $tryRsPath) {
    . $tryRsPath
}

Invoke-Expression (& {
    $hook = if ($PSVersionTable.PSVersion.Major -lt 6) { 'prompt' } else { 'pwd' }
    (zoxide init --hook $hook powershell) -join "`n"
})
