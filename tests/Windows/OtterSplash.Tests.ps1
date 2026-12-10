#Requires -Version 5.1
# Pruebas unitarias de las funciones de OtterSplash.ps1.
# OTTERSPLASH_NO_MAIN=1 permite hacer dot-source sin arrancar Main.
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$env:OTTERSPLASH_NO_MAIN = '1'
. (Join-Path $ProjectRoot 'OtterSplash.ps1')

Describe 'OtterSplash helpers' {
    It 'Test-PositiveInt acepta solo enteros positivos' {
        if (-not (Test-PositiveInt '12')) { throw "'12' deberia ser positivo" }
        if (Test-PositiveInt '0') { throw "'0' no es positivo" }
        if (Test-PositiveInt '-3') { throw "'-3' no es positivo" }
        if (Test-PositiveInt 'abc') { throw "'abc' no es un entero" }
        if (Test-PositiveInt '') { throw "'' no es un entero" }
    }

    It 'Normalize-Jobs limita entre 1 y 32 y usa 3 por defecto' {
        if ((Normalize-Jobs 0) -ne 3) { throw '0 deberia normalizarse a 3' }
        if ((Normalize-Jobs 99) -ne 32) { throw '99 deberia limitarse a 32' }
        if ((Normalize-Jobs 5) -ne 5) { throw '5 deberia mantenerse' }
    }

    It 'ConvertTo-SafeName sustituye caracteres invalidos de Windows' {
        $actual = ConvertTo-SafeName 'a:b*c?"d<e>f|g/h\i'
        if ($actual -ne 'a_b_c__d_e_f_g_h_i') { throw "resultado inesperado: $actual" }
    }

    It 'ConvertTo-QuotedArg cita solo cuando hace falta' {
        if ((ConvertTo-QuotedArg '') -ne '""') { throw 'cadena vacia mal citada' }
        if ((ConvertTo-QuotedArg 'simple') -ne 'simple') { throw 'cadena simple no necesita comillas' }
        if ((ConvertTo-QuotedArg 'a b') -ne '"a b"') { throw 'espacios deberian citarse' }
        if ((ConvertTo-QuotedArg 'di"jo') -ne '"di\"jo"') { throw 'comilla interna mal escapada' }
    }

    It 'ConvertTo-MaskedProxy oculta usuario y clave' {
        $masked = ConvertTo-MaskedProxy 'http://usuario:clave@proxy.local:8080'
        if ($masked -ne 'http://***@proxy.local:8080') { throw "mascara inesperada: $masked" }
        if ((ConvertTo-MaskedProxy 'http://proxy.local:8080') -ne 'http://proxy.local:8080') {
            throw 'una URL sin credenciales no debe cambiar'
        }
        if ((ConvertTo-MaskedProxy '') -ne '') { throw 'cadena vacia mal tratada' }
    }

    It 'Get-BackendArchiveVersion interpreta versiones semanticas' {
        $v = Get-BackendArchiveVersion 'otterrip-backend-v8.0.0.tar.gz'
        if ($null -eq $v -or $v.Major -ne 8 -or $v.Minor -ne 0 -or $v.Build -ne 0) {
            throw "version no reconocida: $v"
        }
        if ($null -ne (Get-BackendArchiveVersion 'otras-cosas.tar.gz')) {
            throw 'un nombre ajeno no debe producir version'
        }
    }

    It 'Apply-QualityChoice aplica el perfil y rechaza opciones invalidas' {
        $script:AFMT = 'mp3'; $script:AQ = '320K'; $script:PP_VALUE = ''; $script:PROFILE_NAME = 'MP3 320 kbps'
        if (-not (Apply-QualityChoice 4)) { throw 'la opcion 4 deberia ser valida' }
        if ($script:AFMT -ne 'flac' -or $script:QUALITY_CHOICE -ne 4) {
            throw "perfil FLAC no aplicado: $($script:AFMT)/$($script:QUALITY_CHOICE)"
        }
        $before = $script:PROFILE_NAME
        if (Apply-QualityChoice 99) { throw 'la opcion 99 no deberia ser valida' }
        if ($script:PROFILE_NAME -ne $before) { throw 'una opcion invalida no debe cambiar el perfil' }
    }

    It 'Get-DurationMatchFilter usa los limites actuales' {
        $script:DUR_MIN = 91
        $script:DUR_MAX = 481
        $actual = Get-DurationMatchFilter
        if ($actual -ne 'duration > 91 & duration <= 481') {
            throw "filtro inesperado: $actual"
        }
    }
}

Describe 'Verificacion SHA-256' {
    It 'extrae el hash de la linea del archivo en SHA2-256SUMS' {
        $text = @'
1111111111111111111111111111111111111111111111111111111111111111  yt-dlp.exe
2222222222222222222222222222222222222222222222222222222222222222  yt-dlp_linux
'@
        $hash = Get-Sha256FromText -Text $text -FileName 'yt-dlp.exe'
        if ($hash -ne ('1' * 64)) { throw "hash inesperado: $hash" }
    }

    It 'Test-FileSha256 acepta el hash correcto y rechaza uno distinto' {
        $file = Join-Path $TestDrive 'hash.txt'
        [IO.File]::WriteAllText($file, 'abc')
        $good = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
        if (-not (Test-FileSha256 -Path $file -ExpectedHash $good -Label 'prueba')) {
            throw 'el hash correcto fue rechazado'
        }
        if (Test-FileSha256 -Path $file -ExpectedHash ('0' * 64) -Label 'prueba') {
            throw 'un hash incorrecto fue aceptado'
        }
    }
}

Describe 'Remove-OldLogs' {
    It 'borra logs de mas de 14 dias y conserva como maximo 20' {
        $dir = Join-Path $TestDrive 'logs'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        for ($i = 0; $i -lt 22; $i++) {
            $p = Join-Path $dir ("ottersplash_reciente_{0:D2}.log" -f $i)
            [IO.File]::WriteAllText($p, 'x')
            (Get-Item -LiteralPath $p).LastWriteTime = (Get-Date).AddDays(-1)
        }
        $old = Join-Path $dir 'ottersplash_antiguo.log'
        [IO.File]::WriteAllText($old, 'x')
        (Get-Item -LiteralPath $old).LastWriteTime = (Get-Date).AddDays(-30)

        $savedDir = $script:LOG_DIR
        try {
            $script:LOG_DIR = $dir
            Remove-OldLogs
        } finally {
            $script:LOG_DIR = $savedDir
        }

        if (Test-Path -LiteralPath $old) { throw 'no se borro el log de mas de 14 dias' }
        $remaining = @(Get-ChildItem -LiteralPath $dir -Filter 'ottersplash_*.log' -ErrorAction SilentlyContinue)
        if ($remaining.Count -ne 20) { throw "quedaron $($remaining.Count) logs, se esperaban 20" }
    }
}

Describe 'Clean-FileNames' {
    It 'renombra ruido de YouTube y cuenta solo exitos' {
        $dir = Join-Path $TestDrive 'nombres'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $noisy = Join-Path $dir 'Bebe Rexha - I Got You [Official Music Video].m4a'
        [IO.File]::WriteAllText($noisy, 'x')
        $alreadyClean = Join-Path $dir 'Artista - Cancion.mp3'
        [IO.File]::WriteAllText($alreadyClean, 'x')

        $count = Clean-FileNames -Folder $dir

        if ($count -ne 1) { throw "se esperaba 1 renombrado, se obtuvo $count" }
        $expected = Join-Path $dir 'Bebe Rexha - I Got You.m4a'
        if (-not (Test-Path -LiteralPath $expected -PathType Leaf)) {
            throw "no se creo el nombre esperado: $expected"
        }
        if (-not (Test-Path -LiteralPath $alreadyClean -PathType Leaf)) {
            throw 'un archivo ya limpio no debe renombrarse'
        }
    }

    It 'evita sobrescribir un archivo existente' {
        $dir = Join-Path $TestDrive 'colision'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $existing = Join-Path $dir 'Cancion.mp3'
        [IO.File]::WriteAllText($existing, 'original')
        $noisy = Join-Path $dir 'Cancion [Official Video].mp3'
        [IO.File]::WriteAllText($noisy, 'nuevo')

        $count = Clean-FileNames -Folder $dir

        if ($count -ne 1) { throw "se esperaba 1 renombrado, se obtuvo $count" }
        if ((Get-Content -LiteralPath $existing -Raw) -ne 'original') {
            throw 'el archivo existente fue sobrescrito'
        }
        if (-not (Test-Path -LiteralPath (Join-Path $dir 'Cancion (1).mp3') -PathType Leaf)) {
            throw 'no se aplico el sufijo anticolision'
        }
    }
}

Describe 'Load-Config' {
    It 'ignora claves desconocidas y valores invalidos' {
        $cfgDir = Join-Path $TestDrive 'config-whitelist'
        New-Item -ItemType Directory -Path $cfgDir -Force | Out-Null
        $cfgFile = Join-Path $cfgDir 'config.json'
        $json = @'
{
  "DUR_MIN": 91,
  "DUR_MAX": 481,
  "NORMALIZE_VOLUME": true,
  "PARALLEL_JOBS": 4,
  "COVER_LOCAL": "C:\\portadas\\tapa.jpg",
  "LYRICS_MODE": "bogus",
  "PARALLEL_JOBS_TOO_BIG": 99
}
'@
        [IO.File]::WriteAllText($cfgFile, $json, (New-Object System.Text.UTF8Encoding($false)))
        $script:CONFIG_DIR = $cfgDir
        $script:CONFIG_FILE = $cfgFile
        $script:DUR_MIN = 60; $script:DUR_MAX = 480
        $script:PARALLEL_JOBS = 3; $script:NORMALIZE_VOLUME = $false
        $script:LYRICS_MODE = 'embed'

        Load-Config

        if ($script:DUR_MIN -ne 91 -or $script:DUR_MAX -ne 481) { throw 'DUR_MIN/DUR_MAX validos no aplicados' }
        if (-not $script:NORMALIZE_VOLUME) { throw 'NORMALIZE_VOLUME no aplicado' }
        if ($script:PARALLEL_JOBS -ne 4) { throw 'PARALLEL_JOBS no aplicado' }
        if ($script:COVER_LOCAL -ne 'C:\portadas\tapa.jpg') { throw 'COVER_LOCAL no aplicado' }
        if ($script:LYRICS_MODE -ne 'embed') { throw 'un valor invalido no debe aplicarse' }
        if (Get-Variable -Name 'PARALLEL_JOBS_TOO_BIG' -Scope Script -ErrorAction SilentlyContinue) {
            throw 'una clave desconocida no debe crear variables'
        }
    }

    It 'restablece el rango de duracion si DUR_MIN >= DUR_MAX' {
        $cfgDir = Join-Path $TestDrive 'config-rango'
        New-Item -ItemType Directory -Path $cfgDir -Force | Out-Null
        $cfgFile = Join-Path $cfgDir 'config.json'
        [IO.File]::WriteAllText($cfgFile, '{"DUR_MIN": 600, "DUR_MAX": 480}', (New-Object System.Text.UTF8Encoding($false)))
        $script:CONFIG_DIR = $cfgDir
        $script:CONFIG_FILE = $cfgFile

        Load-Config

        if ($script:DUR_MIN -ne 60 -or $script:DUR_MAX -ne 480) {
            throw "rango invalido no restablecido: $($script:DUR_MIN)/$($script:DUR_MAX)"
        }
    }

    It 'renombra config.json corrupto en lugar de reutilizarlo' {
        $cfgDir = Join-Path $TestDrive 'config-corrupta'
        New-Item -ItemType Directory -Path $cfgDir -Force | Out-Null
        $cfgFile = Join-Path $cfgDir 'config.json'
        [IO.File]::WriteAllText($cfgFile, '{ esto no es JSON', (New-Object System.Text.UTF8Encoding($false)))
        $script:CONFIG_DIR = $cfgDir
        $script:CONFIG_FILE = $cfgFile

        Load-Config

        if (Test-Path -LiteralPath $cfgFile) { throw 'el config corrupto deberia haberse movido' }
        $backups = @(Get-ChildItem -LiteralPath $cfgDir -Filter 'config.json.corrupt-*' -ErrorAction SilentlyContinue)
        if ($backups.Count -ne 1) { throw "se esperaba 1 copia corrupta, hay $($backups.Count)" }
    }

    It 'Save-Config escribe JSON valido y no deja temporales' {
        $cfgDir = Join-Path $TestDrive 'config-save'
        New-Item -ItemType Directory -Path $cfgDir -Force | Out-Null
        $cfgFile = Join-Path $cfgDir 'config.json'
        $script:CONFIG_DIR = $cfgDir
        $script:CONFIG_FILE = $cfgFile
        $script:DUR_MIN = 91
        $script:DUR_MAX = 481

        Save-Config

        if (-not (Test-Path -LiteralPath $cfgFile -PathType Leaf)) { throw 'no se creo config.json' }
        $obj = Get-Content -LiteralPath $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($obj.DUR_MIN -ne 91 -or $obj.DUR_MAX -ne 481) { throw 'los valores guardados no coinciden' }
        $tmpFiles = @(Get-ChildItem -LiteralPath $cfgDir -Filter 'config.json.tmp-*' -ErrorAction SilentlyContinue)
        if ($tmpFiles.Count -ne 0) { throw 'quedaron archivos temporales de config' }
    }
}

Describe 'Menu avanzado' {
    It 'conserva los menus 1-21 y agrega el 22 sin renumerar' {
        $text = Get-Content -LiteralPath (Join-Path $ProjectRoot 'OtterSplash.ps1') -Raw
        foreach ($n in 1..21) {
            if ($text -notmatch [regex]::Escape("  {c}$n){/}")) {
                throw "falta la entrada de menu $n"
            }
        }
        if ($text -notmatch '\{c\}22\)\{/\} Opciones avanzadas') { throw 'falta la entrada 22' }
        if ($text -notmatch "'22' \{ Show-AdvancedMenu \}") { throw 'el menu 22 no esta conectado' }
        if ($text -notmatch "function Show-AdvancedMenu") { throw 'falta Show-AdvancedMenu' }
    }
}
