@{
    Alias              = 'mi-tv'                 # nombre corto de la carpeta de la ejecución
    Ip                 = '{{IP_TV}}'
    Port               = 5555
    KeepApps           = @('com.google.android.youtube.tv')   # apps que verify.ps1 comprueba y abre
    LauncherCandidates = @('me.efesser.flauncher', 'com.gathin.tvhome')  # no se abren como "app del usuario"
    AnimationTarget    = '0.5'
    BootSettleSeconds  = 180                     # espera tras el arranque antes de medir (antes y después igual)
}
