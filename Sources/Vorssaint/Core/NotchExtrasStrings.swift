// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Liquid Glass, the lock screen's scene, the weather, Focus, the
/// equalizer and the island's hello.
struct NotchExtrasStrings {
    enum Key: String, CaseIterable {
        case liquidGlass, liquidGlassHint, smallIsland
        case albumArt, albumArtHint, albumArtOff, albumArtBlurred, albumArtFullScreen
        case lockLyrics, lockLyricsHint, glassClock, clockFont, roundedFont, widgets, widgetsHint
        case preview, previewHint, fullScreenPlayer, playerHint
        case greetingMorning, greetingAfternoon, greetingEvening, upNext, freeToday
        case editHome, addWidget, clock, shortcuts, vitals, resize, remove, resetLayout, showsWhenRunning
        case date, worldClock, aiSpend, editWidget, width, height, timeZone, nothingCopied, emptyNote
        case rename, privatePlaylist, privatePlaylistHint, spotifyControlHint, privatePlaylistTracks
        case yourLibrary, importLibrary, importLibraryHint, readingSpotify, loadSongs, loadSongsHint, spotifyAccessibilityHint
        case restartSpotify, restartSpotifyHint
        case addPlaylist, playlistHint, library, lyricsTitle, searchSongs, playlists, connectSpotify, connectingSpotify, spotifySteps, clientID, copyAddress, openDashboard, disconnect, spotifyFailed
        case weather, weatherHint, weatherPlace, currentLocation, city, cityPlaceholder, locationDenied, fahrenheit
        case focus, on, off
        case equalizer, equalizerHint, equalizerUnavailable, reset
        case welcome, getStarted, weatherStepTitle, weatherStepSubtitle, allow, notNow
        case lockStepTitle, lockStepSubtitle, continueAction, allSet, allSetSubtitle, openSettings, done
    }

    /// Each text from the language's table, or the English one where it has none.
    init(_ table: [Key: String], fallback: [Key: String]) {
        func text(_ key: Key) -> String { table[key] ?? fallback[key] ?? "" }
        liquidGlass = text(.liquidGlass)
        liquidGlassHint = text(.liquidGlassHint)
        smallIsland = text(.smallIsland)
        albumArt = text(.albumArt)
        albumArtHint = text(.albumArtHint)
        albumArtOff = text(.albumArtOff)
        albumArtBlurred = text(.albumArtBlurred)
        albumArtFullScreen = text(.albumArtFullScreen)
        lockLyrics = text(.lockLyrics)
        lockLyricsHint = text(.lockLyricsHint)
        glassClock = text(.glassClock)
        clockFont = text(.clockFont)
        roundedFont = text(.roundedFont)
        widgets = text(.widgets)
        widgetsHint = text(.widgetsHint)
        preview = text(.preview)
        previewHint = text(.previewHint)
        fullScreenPlayer = text(.fullScreenPlayer)
        playerHint = text(.playerHint)
        greetingMorning = text(.greetingMorning)
        greetingAfternoon = text(.greetingAfternoon)
        greetingEvening = text(.greetingEvening)
        upNext = text(.upNext)
        freeToday = text(.freeToday)
        editHome = text(.editHome)
        addWidget = text(.addWidget)
        clock = text(.clock)
        shortcuts = text(.shortcuts)
        vitals = text(.vitals)
        resize = text(.resize)
        remove = text(.remove)
        resetLayout = text(.resetLayout)
        showsWhenRunning = text(.showsWhenRunning)
        date = text(.date)
        worldClock = text(.worldClock)
        aiSpend = text(.aiSpend)
        editWidget = text(.editWidget)
        width = text(.width)
        height = text(.height)
        timeZone = text(.timeZone)
        nothingCopied = text(.nothingCopied)
        emptyNote = text(.emptyNote)
        rename = text(.rename)
        privatePlaylist = text(.privatePlaylist)
        privatePlaylistHint = text(.privatePlaylistHint)
        spotifyControlHint = text(.spotifyControlHint)
        privatePlaylistTracks = text(.privatePlaylistTracks)
        yourLibrary = text(.yourLibrary)
        importLibrary = text(.importLibrary)
        importLibraryHint = text(.importLibraryHint)
        readingSpotify = text(.readingSpotify)
        loadSongs = text(.loadSongs)
        loadSongsHint = text(.loadSongsHint)
        spotifyAccessibilityHint = text(.spotifyAccessibilityHint)
        restartSpotify = text(.restartSpotify)
        restartSpotifyHint = text(.restartSpotifyHint)
        addPlaylist = text(.addPlaylist)
        playlistHint = text(.playlistHint)
        library = text(.library)
        lyricsTitle = text(.lyricsTitle)
        searchSongs = text(.searchSongs)
        playlists = text(.playlists)
        connectSpotify = text(.connectSpotify)
        connectingSpotify = text(.connectingSpotify)
        spotifySteps = text(.spotifySteps)
        clientID = text(.clientID)
        copyAddress = text(.copyAddress)
        openDashboard = text(.openDashboard)
        disconnect = text(.disconnect)
        spotifyFailed = text(.spotifyFailed)
        weather = text(.weather)
        weatherHint = text(.weatherHint)
        weatherPlace = text(.weatherPlace)
        currentLocation = text(.currentLocation)
        city = text(.city)
        cityPlaceholder = text(.cityPlaceholder)
        locationDenied = text(.locationDenied)
        fahrenheit = text(.fahrenheit)
        focus = text(.focus)
        on = text(.on)
        off = text(.off)
        equalizer = text(.equalizer)
        equalizerHint = text(.equalizerHint)
        equalizerUnavailable = text(.equalizerUnavailable)
        reset = text(.reset)
        welcome = text(.welcome)
        getStarted = text(.getStarted)
        weatherStepTitle = text(.weatherStepTitle)
        weatherStepSubtitle = text(.weatherStepSubtitle)
        allow = text(.allow)
        notNow = text(.notNow)
        lockStepTitle = text(.lockStepTitle)
        lockStepSubtitle = text(.lockStepSubtitle)
        continueAction = text(.continueAction)
        allSet = text(.allSet)
        allSetSubtitle = text(.allSetSubtitle)
        openSettings = text(.openSettings)
        done = text(.done)
    }

    let liquidGlass: String
    let liquidGlassHint: String
    let smallIsland: String
    let albumArt: String
    let albumArtHint: String
    let albumArtOff: String
    let albumArtBlurred: String
    let albumArtFullScreen: String
    let lockLyrics: String
    let lockLyricsHint: String
    let glassClock: String
    let clockFont: String
    let roundedFont: String
    let widgets: String
    let widgetsHint: String
    let preview: String
    let previewHint: String
    let fullScreenPlayer: String
    let playerHint: String
    let greetingMorning: String
    let greetingAfternoon: String
    let greetingEvening: String
    let upNext: String
    let freeToday: String
    let editHome: String
    let addWidget: String
    let clock: String
    let shortcuts: String
    let vitals: String
    let resize: String
    let remove: String
    let resetLayout: String
    let showsWhenRunning: String
    let date: String
    let worldClock: String
    let aiSpend: String
    let editWidget: String
    let width: String
    let height: String
    let timeZone: String
    let nothingCopied: String
    let emptyNote: String
    let rename: String
    let privatePlaylist: String
    let privatePlaylistHint: String
    let spotifyControlHint: String
    let privatePlaylistTracks: String
    let yourLibrary: String
    let importLibrary: String
    let importLibraryHint: String
    let readingSpotify: String
    let loadSongs: String
    let loadSongsHint: String
    let spotifyAccessibilityHint: String
    let restartSpotify: String
    let restartSpotifyHint: String
    let addPlaylist: String
    let playlistHint: String
    let library: String
    let lyricsTitle: String
    let searchSongs: String
    let playlists: String
    let connectSpotify: String
    let connectingSpotify: String
    let spotifySteps: String
    let clientID: String
    let copyAddress: String
    let openDashboard: String
    let disconnect: String
    let spotifyFailed: String
    let weather: String
    let weatherHint: String
    let weatherPlace: String
    let currentLocation: String
    let city: String
    let cityPlaceholder: String
    let locationDenied: String
    let fahrenheit: String
    let focus: String
    let on: String
    let off: String
    let equalizer: String
    let equalizerHint: String
    let equalizerUnavailable: String
    let reset: String
    let welcome: String
    let getStarted: String
    let weatherStepTitle: String
    let weatherStepSubtitle: String
    let allow: String
    let notNow: String
    let lockStepTitle: String
    let lockStepSubtitle: String
    let continueAction: String
    let allSet: String
    let allSetSubtitle: String
    let openSettings: String
    let done: String

    static let tables: [AppLanguage: [Key: String]] = [
        .enUS: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Paste a Spotify playlist link", .playlistHint: "In Spotify, choose Share › Copy link to playlist, then paste it here and press Return.",
            .library: "Library", .lyricsTitle: "Lyrics", .searchSongs: "Search", .playlists: "Playlists", .connectSpotify: "Connect Spotify", .connectingSpotify: "Finish in your browser…", .spotifySteps: "Make an app on Spotify’s developer site, add this address to it as a redirect URI, and paste its Client ID here. You only do this once.", .clientID: "Client ID", .copyAddress: "Copy", .openDashboard: "Open Spotify Developer", .disconnect: "Disconnect", .spotifyFailed: "Spotify didn’t connect. Check the Client ID and the redirect address, then try again.",
            .fullScreenPlayer: "Full Screen Player", .playerHint: "Click anywhere or press Esc to exit",
            .greetingMorning: "Good morning", .greetingAfternoon: "Good afternoon", .greetingEvening: "Good evening", .upNext: "Up next", .freeToday: "Nothing else today",
            .editHome: "Edit Home", .addWidget: "Add widget", .clock: "Clock", .shortcuts: "Shortcuts", .vitals: "Mac", .resize: "Resize", .remove: "Remove", .resetLayout: "Reset", .showsWhenRunning: "Shows while in use",
            .yourLibrary: "Your Library", .importLibrary: "Import from Spotify", .importLibraryHint: "Brings in every playlist and album from the Spotify app, private ones too.", .readingSpotify: "Reading Spotify…", .loadSongs: "Load songs from Spotify", .loadSongsHint: "Spotify doesn’t share a private playlist’s songs online, so Notchwise reads them from the Spotify app.", .spotifyAccessibilityHint: "Notchwise needs Accessibility to read the Spotify app.", .restartSpotify: "Restart Spotify", .restartSpotifyHint: "Spotify has to restart once before Notchwise can read it. A song that’s playing picks up where it left off.",
            .privatePlaylistTracks: "Spotify only shares the songs of public playlists. Play this one from here, or open it in Spotify to see them.",
            .rename: "Rename", .privatePlaylist: "Private playlist", .privatePlaylistHint: "Spotify only names public playlists. Right-click one to rename it, or make it public in Spotify.", .spotifyControlHint: "Allow Notchwise to control Spotify to start playlists from here.",
            .date: "Date", .worldClock: "World Clock", .aiSpend: "AI Spend", .editWidget: "Edit Widget", .width: "Width", .height: "Height", .timeZone: "Time Zone", .nothingCopied: "Nothing copied yet", .emptyNote: "Empty note",
            .smallIsland: "Small",
            .liquidGlassHint: "The open island bends what lies behind it, like glass. Allow Screen Recording to see your windows through it.",
            .albumArt: "Album art",
            .albumArtHint: "While a song plays, its cover takes the lock screen after a moment.",
            .albumArtOff: "Off", .albumArtBlurred: "Blurred", .albumArtFullScreen: "Full Screen",
            .lockLyrics: "Lyrics",
            .lockLyricsHint: "The song’s lyrics light up beside its cover. Uses the island’s lyrics.",
            .glassClock: "Liquid Glass clock",
            .clockFont: "Clock font", .roundedFont: "Rounded",
            .widgets: "Widgets",
            .widgetsHint: "Weather, battery, headphones, Focus and the island’s activities under the clock.",
            .preview: "Preview Lock Screen…",
            .previewHint: "Lock screen preview · click anywhere or press Esc to exit",
            .weather: "Weather",
            .weatherHint: "The local temperature on the lock screen, from Open-Meteo. Only the place is sent.",
            .weatherPlace: "Place", .currentLocation: "Current Location", .city: "City",
            .cityPlaceholder: "City name",
            .locationDenied: "Location access is off for Notchwise. Allow it in System Settings, or choose a city.",
            .fahrenheit: "Fahrenheit",
            .focus: "Focus", .on: "On", .off: "Off",
            .equalizer: "Equalizer",
            .equalizerHint: "Shape this app’s sound with five bands. Only the app you tune is changed.",
            .equalizerUnavailable: "The equalizer needs macOS 14.2 or later.",
            .reset: "Reset",
            .welcome: "Welcome to Notchwise", .getStarted: "Get Started",
            .weatherStepTitle: "Weather at a glance",
            .weatherStepSubtitle: "Notchwise can use your location to show the local weather on your lock screen.",
            .allow: "Allow", .notNow: "Not Now",
            .lockStepTitle: "Your lock screen, reimagined",
            .lockStepSubtitle: "Your music, a clock in Liquid Glass and lyrics that light up, before you sign in.",
            .continueAction: "Continue",
            .allSet: "You’re all set",
            .allSetSubtitle: "Hover over the island any time. Notchwise lives in your menu bar.",
            .openSettings: "Open Settings", .done: "Done",
        ],
        .ptBR: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Cole o link de uma playlist do Spotify", .playlistHint: "No Spotify, escolha Compartilhar › Copiar link da playlist, cole aqui e pressione Return.",
            .library: "Biblioteca", .lyricsTitle: "Letra", .searchSongs: "Buscar", .playlists: "Playlists", .connectSpotify: "Conectar o Spotify", .connectingSpotify: "Termine no navegador…", .spotifySteps: "Crie um app no site para desenvolvedores do Spotify, adicione este endereço como URI de redirecionamento e cole o Client ID aqui. Só é preciso fazer isso uma vez.", .clientID: "Client ID", .copyAddress: "Copiar", .openDashboard: "Abrir Spotify Developer", .disconnect: "Desconectar", .spotifyFailed: "O Spotify não conectou. Verifique o Client ID e o endereço de redirecionamento e tente de novo.",
            .fullScreenPlayer: "Player em Tela Cheia", .playerHint: "Clique em qualquer lugar ou pressione Esc para sair",
            .greetingMorning: "Bom dia", .greetingAfternoon: "Boa tarde", .greetingEvening: "Boa noite", .upNext: "A seguir", .freeToday: "Nada mais hoje",
            .editHome: "Editar início", .addWidget: "Adicionar widget", .clock: "Relógio", .shortcuts: "Atalhos", .vitals: "Mac", .resize: "Redimensionar", .remove: "Remover", .resetLayout: "Redefinir", .showsWhenRunning: "Aparece quando em uso",
            .yourLibrary: "Sua Biblioteca", .importLibrary: "Importar do Spotify", .importLibraryHint: "Traz todas as playlists e álbuns do app Spotify, incluindo os privados.", .readingSpotify: "Lendo o Spotify…", .loadSongs: "Carregar músicas do Spotify", .loadSongsHint: "O Spotify não mostra online as músicas de uma playlist privada, então o Notchwise as lê no app Spotify.", .spotifyAccessibilityHint: "O Notchwise precisa de Acessibilidade para ler o app do Spotify.", .restartSpotify: "Reiniciar o Spotify", .restartSpotifyHint: "O Spotify precisa reiniciar uma vez para o Notchwise poder lê-lo. A música que estiver tocando continua de onde parou.",
            .privatePlaylistTracks: "O Spotify só compartilha as músicas de playlists públicas. Toque esta daqui ou abra no Spotify para vê-las.",
            .rename: "Renomear", .privatePlaylist: "Playlist privada", .privatePlaylistHint: "O Spotify só mostra o nome de playlists públicas. Clique com o botão direito para renomear ou torne-a pública no Spotify.", .spotifyControlHint: "Permita que o Notchwise controle o Spotify para iniciar playlists daqui.",
            .date: "Data", .worldClock: "Relógio mundial", .aiSpend: "Gasto com IA", .editWidget: "Editar widget", .width: "Largura", .height: "Altura", .timeZone: "Fuso horário", .nothingCopied: "Nada copiado ainda", .emptyNote: "Nota vazia",
            .smallIsland: "Pequena",
            .liquidGlassHint: "A ilha aberta curva o que está atrás dela, como vidro. Permita a Gravação de Tela para ver suas janelas através dela.",
            .albumArt: "Capa do álbum",
            .albumArtHint: "Enquanto uma música toca, a capa ocupa a tela bloqueada depois de um instante.",
            .albumArtOff: "Desativada", .albumArtBlurred: "Desfocada", .albumArtFullScreen: "Tela Cheia",
            .lockLyrics: "Letra",
            .lockLyricsHint: "A letra da música se acende ao lado da capa. Usa a letra da ilha.",
            .glassClock: "Relógio em Liquid Glass",
            .clockFont: "Fonte do relógio", .roundedFont: "Arredondada",
            .widgets: "Widgets",
            .widgetsHint: "Clima, bateria, fones, Foco e as atividades da ilha abaixo do relógio.",
            .preview: "Pré-visualizar Tela Bloqueada…",
            .previewHint: "Pré-visualização da tela bloqueada · clique em qualquer lugar ou pressione Esc para sair",
            .weather: "Clima",
            .weatherHint: "A temperatura local na tela bloqueada, pelo Open-Meteo. Só o local é enviado.",
            .weatherPlace: "Local", .currentLocation: "Localização Atual", .city: "Cidade",
            .cityPlaceholder: "Nome da cidade",
            .locationDenied: "O acesso à localização está desativado para o Notchwise. Permita-o nos Ajustes do Sistema ou escolha uma cidade.",
            .fahrenheit: "Fahrenheit",
            .focus: "Foco", .on: "Ativado", .off: "Desativado",
            .equalizer: "Equalizador",
            .equalizerHint: "Ajuste o som deste app com cinco faixas. Só o app ajustado muda.",
            .equalizerUnavailable: "O equalizador requer o macOS 14.2 ou posterior.",
            .reset: "Redefinir",
            .welcome: "Bem-vindo ao Notchwise", .getStarted: "Começar",
            .weatherStepTitle: "O clima num relance",
            .weatherStepSubtitle: "O Notchwise pode usar sua localização para mostrar o clima local na tela bloqueada.",
            .allow: "Permitir", .notNow: "Agora Não",
            .lockStepTitle: "Sua tela bloqueada, reinventada",
            .lockStepSubtitle: "Sua música, um relógio em Liquid Glass e letras que se acendem, antes de você entrar.",
            .continueAction: "Continuar",
            .allSet: "Tudo pronto",
            .allSetSubtitle: "Passe o cursor sobre a ilha quando quiser. O Notchwise fica na barra de menus.",
            .openSettings: "Abrir Ajustes", .done: "OK",
        ],
        .es: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Pega el enlace de una playlist de Spotify", .playlistHint: "En Spotify, elige Compartir › Copiar enlace de la playlist, pégalo aquí y pulsa Retorno.",
            .library: "Biblioteca", .lyricsTitle: "Letra", .searchSongs: "Buscar", .playlists: "Playlists", .connectSpotify: "Conectar Spotify", .connectingSpotify: "Termina en el navegador…", .spotifySteps: "Crea una app en el sitio para desarrolladores de Spotify, añade esta dirección como URI de redirección y pega aquí su Client ID. Solo hay que hacerlo una vez.", .clientID: "Client ID", .copyAddress: "Copiar", .openDashboard: "Abrir Spotify Developer", .disconnect: "Desconectar", .spotifyFailed: "Spotify no se conectó. Revisa el Client ID y la dirección de redirección e inténtalo de nuevo.",
            .fullScreenPlayer: "Reproductor a pantalla completa", .playerHint: "Haz clic en cualquier parte o pulsa Esc para salir",
            .greetingMorning: "Buenos días", .greetingAfternoon: "Buenas tardes", .greetingEvening: "Buenas noches", .upNext: "A continuación", .freeToday: "Nada más por hoy",
            .editHome: "Editar inicio", .addWidget: "Añadir widget", .clock: "Reloj", .shortcuts: "Atajos", .vitals: "Mac", .resize: "Cambiar tamaño", .remove: "Eliminar", .resetLayout: "Restablecer", .showsWhenRunning: "Aparece mientras se usa",
            .yourLibrary: "Tu biblioteca", .importLibrary: "Importar de Spotify", .importLibraryHint: "Trae todas las playlists y álbumes de la app de Spotify, también los privados.", .readingSpotify: "Leyendo Spotify…", .loadSongs: "Cargar canciones de Spotify", .loadSongsHint: "Spotify no comparte en línea las canciones de una playlist privada, así que Notchwise las lee desde la app de Spotify.", .spotifyAccessibilityHint: "Notchwise necesita Accesibilidad para leer la app de Spotify.", .restartSpotify: "Reiniciar Spotify", .restartSpotifyHint: "Spotify tiene que reiniciarse una vez para que Notchwise pueda leerlo. La canción que suene seguirá donde se quedó.",
            .privatePlaylistTracks: "Spotify solo comparte las canciones de las playlists públicas. Reprodúcela desde aquí o ábrela en Spotify para verlas.",
            .rename: "Renombrar", .privatePlaylist: "Playlist privada", .privatePlaylistHint: "Spotify solo muestra el nombre de las playlists públicas. Haz clic derecho para renombrarla o hazla pública en Spotify.", .spotifyControlHint: "Permite que Notchwise controle Spotify para iniciar playlists desde aquí.",
            .date: "Fecha", .worldClock: "Reloj mundial", .aiSpend: "Gasto en IA", .editWidget: "Editar widget", .width: "Ancho", .height: "Alto", .timeZone: "Zona horaria", .nothingCopied: "Aún no se ha copiado nada", .emptyNote: "Nota vacía",
            .smallIsland: "Pequeña",
            .liquidGlassHint: "La isla abierta curva lo que hay detrás, como el vidrio. Permite la grabación de pantalla para ver tus ventanas a través de ella.",
            .albumArt: "Portada del álbum",
            .albumArtHint: "Mientras suena una canción, su portada ocupa la pantalla de bloqueo tras un momento.",
            .albumArtOff: "Desactivada", .albumArtBlurred: "Desenfocada", .albumArtFullScreen: "Pantalla completa",
            .lockLyrics: "Letra",
            .lockLyricsHint: "La letra de la canción se ilumina junto a su portada. Usa la letra de la isla.",
            .glassClock: "Reloj en Liquid Glass",
            .clockFont: "Tipo de letra del reloj", .roundedFont: "Redondeada",
            .widgets: "Widgets",
            .widgetsHint: "El tiempo, la batería, los auriculares, Concentración y las actividades de la isla bajo el reloj.",
            .preview: "Previsualizar pantalla de bloqueo…",
            .previewHint: "Vista previa de la pantalla de bloqueo · haz clic en cualquier parte o pulsa Esc para salir",
            .weather: "Tiempo",
            .weatherHint: "La temperatura local en la pantalla de bloqueo, de Open-Meteo. Solo se envía el lugar.",
            .weatherPlace: "Lugar", .currentLocation: "Ubicación actual", .city: "Ciudad",
            .cityPlaceholder: "Nombre de la ciudad",
            .locationDenied: "El acceso a la ubicación está desactivado para Notchwise. Permítelo en Ajustes del Sistema o elige una ciudad.",
            .fahrenheit: "Fahrenheit",
            .focus: "Concentración", .on: "Activado", .off: "Desactivado",
            .equalizer: "Ecualizador",
            .equalizerHint: "Ajusta el sonido de esta app con cinco bandas. Solo cambia la app que ajustas.",
            .equalizerUnavailable: "El ecualizador requiere macOS 14.2 o posterior.",
            .reset: "Restablecer",
            .welcome: "Te damos la bienvenida a Notchwise", .getStarted: "Empezar",
            .weatherStepTitle: "El tiempo de un vistazo",
            .weatherStepSubtitle: "Notchwise puede usar tu ubicación para mostrar el tiempo local en la pantalla de bloqueo.",
            .allow: "Permitir", .notNow: "Ahora no",
            .lockStepTitle: "Tu pantalla de bloqueo, reinventada",
            .lockStepSubtitle: "Tu música, un reloj en Liquid Glass y letras que se iluminan, antes de iniciar sesión.",
            .continueAction: "Continuar",
            .allSet: "Todo listo",
            .allSetSubtitle: "Pasa el puntero por la isla cuando quieras. Notchwise vive en la barra de menús.",
            .openSettings: "Abrir Ajustes", .done: "OK",
        ],
        .tr: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Bir Spotify çalma listesi bağlantısı yapıştırın", .playlistHint: "Spotify’da Paylaş › Çalma listesi bağlantısını kopyala’yı seçin, buraya yapıştırıp Return’e basın.",
            .library: "Arşiv", .lyricsTitle: "Şarkı Sözleri", .searchSongs: "Ara", .playlists: "Çalma Listeleri", .connectSpotify: "Spotify’ı Bağla", .connectingSpotify: "Tarayıcıda bitirin…", .spotifySteps: "Spotify’ın geliştirici sitesinde bir uygulama oluşturun, bu adresi yönlendirme URI’si olarak ekleyin ve Client ID’sini buraya yapıştırın. Bunu yalnızca bir kez yaparsınız.", .clientID: "Client ID", .copyAddress: "Kopyala", .openDashboard: "Spotify Developer’ı Aç", .disconnect: "Bağlantıyı Kes", .spotifyFailed: "Spotify bağlanamadı. Client ID’yi ve yönlendirme adresini kontrol edip yeniden deneyin.",
            .fullScreenPlayer: "Tam Ekran Oynatıcı", .playerHint: "Çıkmak için herhangi bir yere tıklayın veya Esc’ye basın",
            .greetingMorning: "Günaydın", .greetingAfternoon: "İyi günler", .greetingEvening: "İyi akşamlar", .upNext: "Sıradaki", .freeToday: "Bugün başka bir şey yok",
            .editHome: "Ana Sayfayı Düzenle", .addWidget: "Araç ekle", .clock: "Saat", .shortcuts: "Kısayollar", .vitals: "Mac", .resize: "Boyutlandır", .remove: "Kaldır", .resetLayout: "Sıfırla", .showsWhenRunning: "Kullanımdayken görünür",
            .yourLibrary: "Kitaplığın", .importLibrary: "Spotify’dan İçe Aktar", .importLibraryHint: "Spotify uygulamasındaki tüm çalma listelerini ve albümleri, gizli olanlar dahil, getirir.", .readingSpotify: "Spotify okunuyor…", .loadSongs: "Şarkıları Spotify’dan yükle", .loadSongsHint: "Spotify gizli bir çalma listesinin şarkılarını çevrimiçi paylaşmaz; Notchwise onları Spotify uygulamasından okur.", .spotifyAccessibilityHint: "Notchwise’ın Spotify uygulamasını okuması için Erişilebilirlik izni gerekir.", .restartSpotify: "Spotify’ı yeniden başlat", .restartSpotifyHint: "Notchwise’ın okuyabilmesi için Spotify’ın bir kez yeniden başlaması gerekiyor. Çalan şarkı kaldığı yerden devam eder.",
            .privatePlaylistTracks: "Spotify yalnızca herkese açık çalma listelerinin şarkılarını paylaşır. Bunu buradan çalın ya da şarkıları görmek için Spotify’da açın.",
            .rename: "Yeniden Adlandır", .privatePlaylist: "Gizli çalma listesi", .privatePlaylistHint: "Spotify yalnızca herkese açık çalma listelerinin adını paylaşır. Yeniden adlandırmak için sağ tıklayın ya da Spotify’da herkese açık yapın.", .spotifyControlHint: "Çalma listelerini buradan başlatmak için Notchwise’ın Spotify’ı denetlemesine izin verin.",
            .date: "Tarih", .worldClock: "Dünya Saati", .aiSpend: "Yapay Zekâ Harcaması", .editWidget: "Aracı Düzenle", .width: "Genişlik", .height: "Yükseklik", .timeZone: "Saat Dilimi", .nothingCopied: "Henüz bir şey kopyalanmadı", .emptyNote: "Boş not",
            .smallIsland: "Küçük",
            .liquidGlassHint: "Açık ada, arkasındakini cam gibi büker. Pencerelerinizi içinden görmek için Ekran Kaydı’na izin verin.",
            .albumArt: "Albüm kapağı",
            .albumArtHint: "Bir şarkı çalarken kapağı kısa bir süre sonra kilitli ekranı kaplar.",
            .albumArtOff: "Kapalı", .albumArtBlurred: "Bulanık", .albumArtFullScreen: "Tam Ekran",
            .lockLyrics: "Şarkı sözleri",
            .lockLyricsHint: "Şarkının sözleri kapağın yanında yanar. Adanın şarkı sözlerini kullanır.",
            .glassClock: "Liquid Glass saat",
            .clockFont: "Saat yazı tipi", .roundedFont: "Yuvarlak",
            .widgets: "Araç takımları",
            .widgetsHint: "Saatin altında hava durumu, pil, kulaklık, Odak ve adanın etkinlikleri.",
            .preview: "Kilitli Ekranı Önizle…",
            .previewHint: "Kilitli ekran önizlemesi · çıkmak için herhangi bir yere tıklayın veya Esc’ye basın",
            .weather: "Hava Durumu",
            .weatherHint: "Kilitli ekranda Open-Meteo’dan yerel sıcaklık. Yalnızca konum gönderilir.",
            .weatherPlace: "Yer", .currentLocation: "Geçerli Konum", .city: "Şehir",
            .cityPlaceholder: "Şehir adı",
            .locationDenied: "Notchwise için konum erişimi kapalı. Sistem Ayarları’nda izin verin veya bir şehir seçin.",
            .fahrenheit: "Fahrenhayt",
            .focus: "Odak", .on: "Açık", .off: "Kapalı",
            .equalizer: "Ekolayzır",
            .equalizerHint: "Bu uygulamanın sesini beş bantla şekillendirin. Yalnızca ayarladığınız uygulama değişir.",
            .equalizerUnavailable: "Ekolayzır macOS 14.2 veya sonrasını gerektirir.",
            .reset: "Sıfırla",
            .welcome: "Notchwise’a hoş geldiniz", .getStarted: "Başlayın",
            .weatherStepTitle: "Bir bakışta hava durumu",
            .weatherStepSubtitle: "Notchwise, kilitli ekranda yerel hava durumunu göstermek için konumunuzu kullanabilir.",
            .allow: "İzin Ver", .notNow: "Şimdi Değil",
            .lockStepTitle: "Yeniden tasarlanmış kilitli ekranınız",
            .lockStepSubtitle: "Oturum açmadan önce müziğiniz, Liquid Glass bir saat ve yanan şarkı sözleri.",
            .continueAction: "Devam",
            .allSet: "Her şey hazır",
            .allSetSubtitle: "İstediğiniz zaman imleci adanın üzerine getirin. Notchwise menü çubuğunuzda yaşar.",
            .openSettings: "Ayarları Aç", .done: "Bitti",
        ],
        .ru: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Вставьте ссылку на плейлист Spotify", .playlistHint: "В Spotify выберите «Поделиться» › «Копировать ссылку на плейлист», вставьте её сюда и нажмите Return.",
            .library: "Медиатека", .lyricsTitle: "Текст", .searchSongs: "Поиск", .playlists: "Плейлисты", .connectSpotify: "Подключить Spotify", .connectingSpotify: "Завершите в браузере…", .spotifySteps: "Создайте приложение на сайте Spotify для разработчиков, добавьте этот адрес как Redirect URI и вставьте сюда его Client ID. Это нужно сделать один раз.", .clientID: "Client ID", .copyAddress: "Скопировать", .openDashboard: "Открыть Spotify Developer", .disconnect: "Отключить", .spotifyFailed: "Spotify не подключился. Проверьте Client ID и адрес перенаправления и попробуйте снова.",
            .fullScreenPlayer: "Плеер во весь экран", .playerHint: "Нажмите в любом месте или Esc, чтобы выйти",
            .greetingMorning: "Доброе утро", .greetingAfternoon: "Добрый день", .greetingEvening: "Добрый вечер", .upNext: "Далее", .freeToday: "На сегодня всё",
            .editHome: "Изменить главную", .addWidget: "Добавить виджет", .clock: "Часы", .shortcuts: "Быстрые действия", .vitals: "Mac", .resize: "Изменить размер", .remove: "Удалить", .resetLayout: "Сбросить", .showsWhenRunning: "Показывается при использовании",
            .yourLibrary: "Ваша медиатека", .importLibrary: "Импорт из Spotify", .importLibraryHint: "Переносит все плейлисты и альбомы из приложения Spotify, включая закрытые.", .readingSpotify: "Чтение Spotify…", .loadSongs: "Загрузить песни из Spotify", .loadSongsHint: "Spotify не показывает песни закрытого плейлиста в сети, поэтому Notchwise читает их из приложения Spotify.", .spotifyAccessibilityHint: "Notchwise нужен доступ к Универсальному доступу, чтобы читать приложение Spotify.", .restartSpotify: "Перезапустить Spotify", .restartSpotifyHint: "Spotify нужно один раз перезапустить, чтобы Notchwise мог его читать. Играющая песня продолжится с того же места.",
            .privatePlaylistTracks: "Spotify показывает песни только открытых плейлистов. Запустите этот отсюда или откройте его в Spotify, чтобы увидеть песни.",
            .rename: "Переименовать", .privatePlaylist: "Закрытый плейлист", .privatePlaylistHint: "Spotify показывает названия только открытых плейлистов. Нажмите правой кнопкой, чтобы переименовать, или сделайте его открытым в Spotify.", .spotifyControlHint: "Разрешите Notchwise управлять Spotify, чтобы запускать плейлисты отсюда.",
            .date: "Дата", .worldClock: "Мировые часы", .aiSpend: "Расходы на ИИ", .editWidget: "Изменить виджет", .width: "Ширина", .height: "Высота", .timeZone: "Часовой пояс", .nothingCopied: "Пока ничего не скопировано", .emptyNote: "Пустая заметка",
            .smallIsland: "Маленький",
            .liquidGlassHint: "Открытый остров преломляет то, что за ним, как стекло. Разрешите запись экрана, чтобы видеть сквозь него свои окна.",
            .albumArt: "Обложка альбома",
            .albumArtHint: "Пока играет песня, её обложка через мгновение занимает экран блокировки.",
            .albumArtOff: "Выкл.", .albumArtBlurred: "Размытая", .albumArtFullScreen: "Во весь экран",
            .lockLyrics: "Текст песни",
            .lockLyricsHint: "Текст песни подсвечивается рядом с обложкой. Используется текст из острова.",
            .glassClock: "Часы Liquid Glass",
            .clockFont: "Шрифт часов", .roundedFont: "Скруглённый",
            .widgets: "Виджеты",
            .widgetsHint: "Погода, аккумулятор, наушники, фокусирование и активности острова под часами.",
            .preview: "Просмотреть экран блокировки…",
            .previewHint: "Просмотр экрана блокировки · нажмите в любом месте или Esc, чтобы выйти",
            .weather: "Погода",
            .weatherHint: "Местная температура на экране блокировки из Open-Meteo. Передаётся только место.",
            .weatherPlace: "Место", .currentLocation: "Текущая геопозиция", .city: "Город",
            .cityPlaceholder: "Название города",
            .locationDenied: "Доступ к геопозиции для Notchwise выключен. Разрешите его в Системных настройках или выберите город.",
            .fahrenheit: "Фаренгейт",
            .focus: "Фокусирование", .on: "Вкл.", .off: "Выкл.",
            .equalizer: "Эквалайзер",
            .equalizerHint: "Настройте звук этого приложения пятью полосами. Меняется только настраиваемое приложение.",
            .equalizerUnavailable: "Для эквалайзера нужна macOS 14.2 или новее.",
            .reset: "Сбросить",
            .welcome: "Добро пожаловать в Notchwise", .getStarted: "Начать",
            .weatherStepTitle: "Погода с первого взгляда",
            .weatherStepSubtitle: "Notchwise может использовать вашу геопозицию, чтобы показывать местную погоду на экране блокировки.",
            .allow: "Разрешить", .notNow: "Не сейчас",
            .lockStepTitle: "Новый экран блокировки",
            .lockStepSubtitle: "Ваша музыка, часы Liquid Glass и подсвеченный текст песен ещё до входа в систему.",
            .continueAction: "Продолжить",
            .allSet: "Всё готово",
            .allSetSubtitle: "Наведите указатель на остров в любой момент. Notchwise живёт в строке меню.",
            .openSettings: "Открыть настройки", .done: "Готово",
        ],
        .uk: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Вставте посилання на плейлист Spotify", .playlistHint: "У Spotify виберіть «Поділитися» › «Копіювати посилання на плейлист», вставте його сюди й натисніть Return.",
            .library: "Медіатека", .lyricsTitle: "Текст", .searchSongs: "Пошук", .playlists: "Плейлисти", .connectSpotify: "Підключити Spotify", .connectingSpotify: "Завершіть у браузері…", .spotifySteps: "Створіть програму на сайті Spotify для розробників, додайте цю адресу як Redirect URI і вставте сюди її Client ID. Це потрібно зробити один раз.", .clientID: "Client ID", .copyAddress: "Скопіювати", .openDashboard: "Відкрити Spotify Developer", .disconnect: "Відключити", .spotifyFailed: "Spotify не підключився. Перевірте Client ID і адресу перенаправлення та спробуйте знову.",
            .fullScreenPlayer: "Плеєр на весь екран", .playerHint: "Клацніть будь-де або натисніть Esc, щоб вийти",
            .greetingMorning: "Доброго ранку", .greetingAfternoon: "Доброго дня", .greetingEvening: "Доброго вечора", .upNext: "Далі", .freeToday: "На сьогодні все",
            .editHome: "Змінити головну", .addWidget: "Додати віджет", .clock: "Годинник", .shortcuts: "Швидкі дії", .vitals: "Mac", .resize: "Змінити розмір", .remove: "Вилучити", .resetLayout: "Скинути", .showsWhenRunning: "Показується під час використання",
            .yourLibrary: "Ваша медіатека", .importLibrary: "Імпорт зі Spotify", .importLibraryHint: "Переносить усі плейлисти й альбоми із застосунку Spotify, зокрема приватні.", .readingSpotify: "Читання Spotify…", .loadSongs: "Завантажити пісні зі Spotify", .loadSongsHint: "Spotify не показує пісні приватного плейлиста в мережі, тож Notchwise читає їх із застосунку Spotify.", .spotifyAccessibilityHint: "Notchwise потрібен доступ до Універсального доступу, щоб читати програму Spotify.", .restartSpotify: "Перезапустити Spotify", .restartSpotifyHint: "Spotify треба один раз перезапустити, щоб Notchwise міг його читати. Пісня, що грає, продовжиться з того ж місця.",
            .privatePlaylistTracks: "Spotify показує пісні лише відкритих плейлистів. Запустіть цей звідси або відкрийте його в Spotify, щоб побачити пісні.",
            .rename: "Перейменувати", .privatePlaylist: "Приватний плейлист", .privatePlaylistHint: "Spotify показує назви лише відкритих плейлистів. Клацніть правою кнопкою, щоб перейменувати, або зробіть його відкритим у Spotify.", .spotifyControlHint: "Дозвольте Notchwise керувати Spotify, щоб запускати плейлисти звідси.",
            .date: "Дата", .worldClock: "Світовий час", .aiSpend: "Витрати на ШІ", .editWidget: "Змінити віджет", .width: "Ширина", .height: "Висота", .timeZone: "Часовий пояс", .nothingCopied: "Поки нічого не скопійовано", .emptyNote: "Порожня нотатка",
            .smallIsland: "Маленький",
            .liquidGlassHint: "Відкритий острів заломлює те, що за ним, як скло. Дозвольте запис екрана, щоб бачити крізь нього свої вікна.",
            .albumArt: "Обкладинка альбому",
            .albumArtHint: "Поки грає пісня, її обкладинка за мить займає екран блокування.",
            .albumArtOff: "Вимк.", .albumArtBlurred: "Розмита", .albumArtFullScreen: "На весь екран",
            .lockLyrics: "Текст пісні",
            .lockLyricsHint: "Текст пісні підсвічується поруч з обкладинкою. Використовується текст з острова.",
            .glassClock: "Годинник Liquid Glass",
            .clockFont: "Шрифт годинника", .roundedFont: "Заокруглений",
            .widgets: "Віджети",
            .widgetsHint: "Погода, акумулятор, навушники, зосередження й активності острова під годинником.",
            .preview: "Переглянути екран блокування…",
            .previewHint: "Перегляд екрана блокування · клацніть будь-де або натисніть Esc, щоб вийти",
            .weather: "Погода",
            .weatherHint: "Місцева температура на екрані блокування з Open-Meteo. Надсилається лише місце.",
            .weatherPlace: "Місце", .currentLocation: "Поточне розташування", .city: "Місто",
            .cityPlaceholder: "Назва міста",
            .locationDenied: "Доступ до розташування для Notchwise вимкнено. Дозвольте його в Системних параметрах або виберіть місто.",
            .fahrenheit: "Фаренгейт",
            .focus: "Зосередження", .on: "Увімк.", .off: "Вимк.",
            .equalizer: "Еквалайзер",
            .equalizerHint: "Налаштуйте звук цієї програми п’ятьма смугами. Змінюється лише програма, яку ви налаштовуєте.",
            .equalizerUnavailable: "Для еквалайзера потрібна macOS 14.2 або новіша.",
            .reset: "Скинути",
            .welcome: "Вітаємо в Notchwise", .getStarted: "Почати",
            .weatherStepTitle: "Погода з першого погляду",
            .weatherStepSubtitle: "Notchwise може використовувати ваше розташування, щоб показувати місцеву погоду на екрані блокування.",
            .allow: "Дозволити", .notNow: "Не зараз",
            .lockStepTitle: "Новий екран блокування",
            .lockStepSubtitle: "Ваша музика, годинник Liquid Glass і підсвічений текст пісень ще до входу.",
            .continueAction: "Продовжити",
            .allSet: "Усе готово",
            .allSetSubtitle: "Наведіть курсор на острів будь-коли. Notchwise живе в рядку меню.",
            .openSettings: "Відкрити параметри", .done: "Готово",
        ],
        .sk: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Vložte odkaz na playlist zo Spotify", .playlistHint: "V Spotify zvoľte Zdieľať › Kopírovať odkaz na playlist, vložte ho sem a stlačte Return.",
            .library: "Knižnica", .lyricsTitle: "Text", .searchSongs: "Hľadať", .playlists: "Playlisty", .connectSpotify: "Pripojiť Spotify", .connectingSpotify: "Dokončite v prehliadači…", .spotifySteps: "Vytvorte aplikáciu na vývojárskej stránke Spotify, pridajte túto adresu ako Redirect URI a vložte sem jej Client ID. Stačí to urobiť raz.", .clientID: "Client ID", .copyAddress: "Kopírovať", .openDashboard: "Otvoriť Spotify Developer", .disconnect: "Odpojiť", .spotifyFailed: "Spotify sa nepripojil. Skontrolujte Client ID a adresu presmerovania a skúste to znova.",
            .fullScreenPlayer: "Prehrávač na celú obrazovku", .playerHint: "Kliknite kdekoľvek alebo stlačte Esc",
            .greetingMorning: "Dobré ráno", .greetingAfternoon: "Dobrý deň", .greetingEvening: "Dobrý večer", .upNext: "Ďalej", .freeToday: "Dnes už nič",
            .editHome: "Upraviť domov", .addWidget: "Pridať widget", .clock: "Hodiny", .shortcuts: "Skratky", .vitals: "Mac", .resize: "Zmeniť veľkosť", .remove: "Odstrániť", .resetLayout: "Obnoviť", .showsWhenRunning: "Zobrazí sa počas používania",
            .yourLibrary: "Vaša knižnica", .importLibrary: "Importovať zo Spotify", .importLibraryHint: "Prenesie všetky playlisty a albumy z aplikácie Spotify, aj súkromné.", .readingSpotify: "Čítam Spotify…", .loadSongs: "Načítať skladby zo Spotify", .loadSongsHint: "Spotify nezdieľa skladby súkromného playlistu online, takže ich Notchwise načíta z aplikácie Spotify.", .spotifyAccessibilityHint: "Notchwise potrebuje Prístupnosť, aby mohol čítať aplikáciu Spotify.", .restartSpotify: "Reštartovať Spotify", .restartSpotifyHint: "Spotify sa musí raz reštartovať, aby ho Notchwise mohol čítať. Hrajúca skladba bude pokračovať tam, kde prestala.",
            .privatePlaylistTracks: "Spotify zdieľa skladby iba z verejných playlistov. Prehrajte tento odtiaľto alebo ho otvorte v Spotify a pozrite si skladby.",
            .rename: "Premenovať", .privatePlaylist: "Súkromný playlist", .privatePlaylistHint: "Spotify zobrazuje názvy iba verejných playlistov. Kliknite pravým tlačidlom a premenujte ho alebo ho v Spotify zverejnite.", .spotifyControlHint: "Povoľte Notchwise ovládať Spotify, aby ste mohli spúšťať playlisty odtiaľto.",
            .date: "Dátum", .worldClock: "Svetový čas", .aiSpend: "Výdavky na AI", .editWidget: "Upraviť widget", .width: "Šírka", .height: "Výška", .timeZone: "Časové pásmo", .nothingCopied: "Zatiaľ nič neskopírované", .emptyNote: "Prázdna poznámka",
            .smallIsland: "Malý",
            .liquidGlassHint: "Otvorený ostrov láme to, čo je za ním, ako sklo. Povoľte nahrávanie obrazovky, aby ste cez neho videli svoje okná.",
            .albumArt: "Obal albumu",
            .albumArtHint: "Kým hrá skladba, jej obal po chvíli zaplní zamknutú obrazovku.",
            .albumArtOff: "Vypnutý", .albumArtBlurred: "Rozmazaný", .albumArtFullScreen: "Na celú obrazovku",
            .lockLyrics: "Text skladby",
            .lockLyricsHint: "Text skladby sa rozsvieti vedľa jej obalu. Používa text z ostrova.",
            .glassClock: "Hodiny Liquid Glass",
            .clockFont: "Písmo hodín", .roundedFont: "Zaoblené",
            .widgets: "Widgety",
            .widgetsHint: "Počasie, batéria, slúchadlá, Sústredenie a aktivity ostrova pod hodinami.",
            .preview: "Zobraziť náhľad zamknutej obrazovky…",
            .previewHint: "Náhľad zamknutej obrazovky · kliknite kdekoľvek alebo stlačte Esc",
            .weather: "Počasie",
            .weatherHint: "Miestna teplota na zamknutej obrazovke z Open-Meteo. Odosiela sa len miesto.",
            .weatherPlace: "Miesto", .currentLocation: "Aktuálna poloha", .city: "Mesto",
            .cityPlaceholder: "Názov mesta",
            .locationDenied: "Prístup k polohe je pre Notchwise vypnutý. Povoľte ho v Systémových nastaveniach alebo vyberte mesto.",
            .fahrenheit: "Fahrenheit",
            .focus: "Sústredenie", .on: "Zapnuté", .off: "Vypnuté",
            .equalizer: "Ekvalizér",
            .equalizerHint: "Upravte zvuk tejto aplikácie piatimi pásmami. Zmení sa len aplikácia, ktorú upravujete.",
            .equalizerUnavailable: "Ekvalizér vyžaduje macOS 14.2 alebo novší.",
            .reset: "Obnoviť",
            .welcome: "Vitajte v Notchwise", .getStarted: "Začať",
            .weatherStepTitle: "Počasie na prvý pohľad",
            .weatherStepSubtitle: "Notchwise môže použiť vašu polohu na zobrazenie miestneho počasia na zamknutej obrazovke.",
            .allow: "Povoliť", .notNow: "Teraz nie",
            .lockStepTitle: "Nová zamknutá obrazovka",
            .lockStepSubtitle: "Vaša hudba, hodiny Liquid Glass a rozsvietené texty ešte pred prihlásením.",
            .continueAction: "Pokračovať",
            .allSet: "Všetko je pripravené",
            .allSetSubtitle: "Kedykoľvek prejdite kurzorom nad ostrov. Notchwise žije v lište ponúk.",
            .openSettings: "Otvoriť nastavenia", .done: "Hotovo",
        ],
        .de: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Link zu einer Spotify-Playlist einfügen", .playlistHint: "Wähle in Spotify Teilen › Link zur Playlist kopieren, füge ihn hier ein und drücke den Zeilenschalter.",
            .library: "Mediathek", .lyricsTitle: "Liedtext", .searchSongs: "Suchen", .playlists: "Playlists", .connectSpotify: "Spotify verbinden", .connectingSpotify: "Im Browser abschließen …", .spotifySteps: "Erstelle auf Spotifys Entwicklerseite eine App, füge diese Adresse als Redirect-URI hinzu und füge hier ihre Client-ID ein. Das ist nur einmal nötig.", .clientID: "Client-ID", .copyAddress: "Kopieren", .openDashboard: "Spotify Developer öffnen", .disconnect: "Trennen", .spotifyFailed: "Spotify wurde nicht verbunden. Prüfe die Client-ID und die Weiterleitungsadresse und versuche es erneut.",
            .fullScreenPlayer: "Vollbild-Player", .playerHint: "Irgendwo klicken oder Esc drücken zum Beenden",
            .greetingMorning: "Guten Morgen", .greetingAfternoon: "Guten Tag", .greetingEvening: "Guten Abend", .upNext: "Als Nächstes", .freeToday: "Heute nichts mehr",
            .editHome: "Start bearbeiten", .addWidget: "Widget hinzufügen", .clock: "Uhr", .shortcuts: "Kurzbefehle", .vitals: "Mac", .resize: "Größe ändern", .remove: "Entfernen", .resetLayout: "Zurücksetzen", .showsWhenRunning: "Erscheint bei Verwendung",
            .yourLibrary: "Deine Bibliothek", .importLibrary: "Aus Spotify importieren", .importLibraryHint: "Holt alle Playlists und Alben aus der Spotify-App, auch private.", .readingSpotify: "Spotify wird gelesen …", .loadSongs: "Songs aus Spotify laden", .loadSongsHint: "Spotify teilt die Songs einer privaten Playlist nicht online, deshalb liest Notchwise sie aus der Spotify-App.", .spotifyAccessibilityHint: "Notchwise braucht Bedienungshilfen, um die Spotify-App zu lesen.", .restartSpotify: "Spotify neu starten", .restartSpotifyHint: "Spotify muss einmal neu starten, damit Notchwise es lesen kann. Ein laufender Song macht dort weiter, wo er war.",
            .privatePlaylistTracks: "Spotify zeigt nur die Songs öffentlicher Playlists. Spiel diese von hier ab oder öffne sie in Spotify, um sie zu sehen.",
            .rename: "Umbenennen", .privatePlaylist: "Private Playlist", .privatePlaylistHint: "Spotify zeigt nur die Namen öffentlicher Playlists. Rechtsklick zum Umbenennen, oder mach sie in Spotify öffentlich.", .spotifyControlHint: "Erlaube Notchwise, Spotify zu steuern, um Playlists von hier zu starten.",
            .date: "Datum", .worldClock: "Weltuhr", .aiSpend: "KI-Ausgaben", .editWidget: "Widget bearbeiten", .width: "Breite", .height: "Höhe", .timeZone: "Zeitzone", .nothingCopied: "Noch nichts kopiert", .emptyNote: "Leere Notiz",
            .smallIsland: "Klein",
            .liquidGlassHint: "Die geöffnete Insel bricht, was hinter ihr liegt, wie Glas. Erlaube die Bildschirmaufnahme, um deine Fenster durch sie zu sehen.",
            .albumArt: "Albumcover",
            .albumArtHint: "Während ein Titel läuft, füllt sein Cover nach einem Moment den Sperrbildschirm.",
            .albumArtOff: "Aus", .albumArtBlurred: "Unscharf", .albumArtFullScreen: "Vollbild",
            .lockLyrics: "Liedtext",
            .lockLyricsHint: "Der Liedtext leuchtet neben dem Cover auf. Nutzt die Liedtexte der Insel.",
            .glassClock: "Uhr in Liquid Glass",
            .clockFont: "Schrift der Uhr", .roundedFont: "Abgerundet",
            .widgets: "Widgets",
            .widgetsHint: "Wetter, Batterie, Kopfhörer, Fokus und die Aktivitäten der Insel unter der Uhr.",
            .preview: "Sperrbildschirm-Vorschau …",
            .previewHint: "Vorschau des Sperrbildschirms · irgendwo klicken oder Esc drücken zum Beenden",
            .weather: "Wetter",
            .weatherHint: "Die lokale Temperatur auf dem Sperrbildschirm, von Open-Meteo. Nur der Ort wird gesendet.",
            .weatherPlace: "Ort", .currentLocation: "Aktueller Ort", .city: "Stadt",
            .cityPlaceholder: "Name der Stadt",
            .locationDenied: "Der Ortungszugriff ist für Notchwise aus. Erlaube ihn in den Systemeinstellungen oder wähle eine Stadt.",
            .fahrenheit: "Fahrenheit",
            .focus: "Fokus", .on: "Ein", .off: "Aus",
            .equalizer: "Equalizer",
            .equalizerHint: "Forme den Klang dieser App mit fünf Bändern. Nur die App, die du einstellst, ändert sich.",
            .equalizerUnavailable: "Der Equalizer benötigt macOS 14.2 oder neuer.",
            .reset: "Zurücksetzen",
            .welcome: "Willkommen bei Notchwise", .getStarted: "Los geht’s",
            .weatherStepTitle: "Das Wetter auf einen Blick",
            .weatherStepSubtitle: "Notchwise kann deinen Standort nutzen, um das lokale Wetter auf dem Sperrbildschirm zu zeigen.",
            .allow: "Erlauben", .notNow: "Nicht jetzt",
            .lockStepTitle: "Dein Sperrbildschirm, neu gedacht",
            .lockStepSubtitle: "Deine Musik, eine Uhr in Liquid Glass und leuchtende Liedtexte, noch vor der Anmeldung.",
            .continueAction: "Weiter",
            .allSet: "Alles bereit",
            .allSetSubtitle: "Fahre jederzeit über die Insel. Notchwise wohnt in deiner Menüleiste.",
            .openSettings: "Einstellungen öffnen", .done: "Fertig",
        ],
        .fr: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Collez le lien d’une playlist Spotify", .playlistHint: "Dans Spotify, choisissez Partager › Copier le lien de la playlist, collez-le ici et appuyez sur Retour.",
            .library: "Bibliothèque", .lyricsTitle: "Paroles", .searchSongs: "Rechercher", .playlists: "Playlists", .connectSpotify: "Connecter Spotify", .connectingSpotify: "Terminez dans le navigateur…", .spotifySteps: "Créez une app sur le site développeurs de Spotify, ajoutez-y cette adresse comme URI de redirection et collez ici son Client ID. À faire une seule fois.", .clientID: "Client ID", .copyAddress: "Copier", .openDashboard: "Ouvrir Spotify Developer", .disconnect: "Déconnecter", .spotifyFailed: "Spotify ne s’est pas connecté. Vérifiez le Client ID et l’adresse de redirection, puis réessayez.",
            .fullScreenPlayer: "Lecteur plein écran", .playerHint: "Cliquez n’importe où ou appuyez sur Échap pour quitter",
            .greetingMorning: "Bonjour", .greetingAfternoon: "Bon après-midi", .greetingEvening: "Bonsoir", .upNext: "À suivre", .freeToday: "Plus rien aujourd’hui",
            .editHome: "Modifier l’accueil", .addWidget: "Ajouter un widget", .clock: "Horloge", .shortcuts: "Raccourcis", .vitals: "Mac", .resize: "Redimensionner", .remove: "Supprimer", .resetLayout: "Réinitialiser", .showsWhenRunning: "S’affiche pendant l’utilisation",
            .yourLibrary: "Votre bibliothèque", .importLibrary: "Importer depuis Spotify", .importLibraryHint: "Importe toutes les playlists et tous les albums de l’app Spotify, privés compris.", .readingSpotify: "Lecture de Spotify…", .loadSongs: "Charger les titres depuis Spotify", .loadSongsHint: "Spotify ne partage pas en ligne les titres d’une playlist privée : Notchwise les lit dans l’app Spotify.", .spotifyAccessibilityHint: "Notchwise a besoin de l’Accessibilité pour lire l’app Spotify.", .restartSpotify: "Redémarrer Spotify", .restartSpotifyHint: "Spotify doit redémarrer une fois pour que Notchwise puisse le lire. Le titre en cours reprend là où il s’était arrêté.",
            .privatePlaylistTracks: "Spotify ne partage que les titres des playlists publiques. Lancez celle-ci d’ici ou ouvrez-la dans Spotify pour les voir.",
            .rename: "Renommer", .privatePlaylist: "Playlist privée", .privatePlaylistHint: "Spotify n’indique que le nom des playlists publiques. Clic droit pour la renommer, ou rendez-la publique dans Spotify.", .spotifyControlHint: "Autorisez Notchwise à contrôler Spotify pour lancer des playlists d’ici.",
            .date: "Date", .worldClock: "Horloge mondiale", .aiSpend: "Dépenses IA", .editWidget: "Modifier le widget", .width: "Largeur", .height: "Hauteur", .timeZone: "Fuseau horaire", .nothingCopied: "Rien de copié pour l’instant", .emptyNote: "Note vide",
            .smallIsland: "Petite",
            .liquidGlassHint: "L’île ouverte courbe ce qui se trouve derrière elle, comme du verre. Autorisez l’enregistrement de l’écran pour voir vos fenêtres à travers.",
            .albumArt: "Pochette de l’album",
            .albumArtHint: "Pendant la lecture d’un morceau, sa pochette occupe l’écran verrouillé au bout d’un instant.",
            .albumArtOff: "Désactivée", .albumArtBlurred: "Floutée", .albumArtFullScreen: "Plein écran",
            .lockLyrics: "Paroles",
            .lockLyricsHint: "Les paroles s’illuminent à côté de la pochette. Utilise les paroles de l’île.",
            .glassClock: "Horloge en Liquid Glass",
            .clockFont: "Police de l’horloge", .roundedFont: "Arrondie",
            .widgets: "Widgets",
            .widgetsHint: "Météo, batterie, écouteurs, Concentration et activités de l’île sous l’horloge.",
            .preview: "Aperçu de l’écran verrouillé…",
            .previewHint: "Aperçu de l’écran verrouillé · cliquez n’importe où ou appuyez sur Échap pour quitter",
            .weather: "Météo",
            .weatherHint: "La température locale sur l’écran verrouillé, fournie par Open-Meteo. Seul le lieu est envoyé.",
            .weatherPlace: "Lieu", .currentLocation: "Position actuelle", .city: "Ville",
            .cityPlaceholder: "Nom de la ville",
            .locationDenied: "L’accès à la position est désactivé pour Notchwise. Autorisez-le dans Réglages Système ou choisissez une ville.",
            .fahrenheit: "Fahrenheit",
            .focus: "Concentration", .on: "Activé", .off: "Désactivé",
            .equalizer: "Égaliseur",
            .equalizerHint: "Façonnez le son de cette app sur cinq bandes. Seule l’app réglée change.",
            .equalizerUnavailable: "L’égaliseur nécessite macOS 14.2 ou ultérieur.",
            .reset: "Réinitialiser",
            .welcome: "Bienvenue dans Notchwise", .getStarted: "Commencer",
            .weatherStepTitle: "La météo d’un coup d’œil",
            .weatherStepSubtitle: "Notchwise peut utiliser votre position pour afficher la météo locale sur l’écran verrouillé.",
            .allow: "Autoriser", .notNow: "Plus tard",
            .lockStepTitle: "Votre écran verrouillé, réinventé",
            .lockStepSubtitle: "Votre musique, une horloge en Liquid Glass et des paroles qui s’illuminent, avant même de vous connecter.",
            .continueAction: "Continuer",
            .allSet: "Tout est prêt",
            .allSetSubtitle: "Survolez l’île à tout moment. Notchwise vit dans votre barre des menus.",
            .openSettings: "Ouvrir les réglages", .done: "Terminé",
        ],
        .it: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Incolla il link di una playlist Spotify", .playlistHint: "In Spotify scegli Condividi › Copia link della playlist, incollalo qui e premi Invio.",
            .library: "Libreria", .lyricsTitle: "Testo", .searchSongs: "Cerca", .playlists: "Playlist", .connectSpotify: "Collega Spotify", .connectingSpotify: "Completa nel browser…", .spotifySteps: "Crea un’app sul sito per sviluppatori di Spotify, aggiungi questo indirizzo come URI di reindirizzamento e incolla qui il suo Client ID. Va fatto una volta sola.", .clientID: "Client ID", .copyAddress: "Copia", .openDashboard: "Apri Spotify Developer", .disconnect: "Scollega", .spotifyFailed: "Spotify non si è collegato. Controlla il Client ID e l’indirizzo di reindirizzamento, poi riprova.",
            .fullScreenPlayer: "Player a tutto schermo", .playerHint: "Fai clic ovunque o premi Esc per uscire",
            .greetingMorning: "Buongiorno", .greetingAfternoon: "Buon pomeriggio", .greetingEvening: "Buonasera", .upNext: "Prossimo", .freeToday: "Nient’altro per oggi",
            .editHome: "Modifica Home", .addWidget: "Aggiungi widget", .clock: "Orologio", .shortcuts: "Scorciatoie", .vitals: "Mac", .resize: "Ridimensiona", .remove: "Rimuovi", .resetLayout: "Ripristina", .showsWhenRunning: "Appare durante l’uso",
            .yourLibrary: "La tua libreria", .importLibrary: "Importa da Spotify", .importLibraryHint: "Importa tutte le playlist e gli album dall’app Spotify, anche quelli privati.", .readingSpotify: "Lettura di Spotify…", .loadSongs: "Carica i brani da Spotify", .loadSongsHint: "Spotify non condivide online i brani di una playlist privata, quindi Notchwise li legge dall’app Spotify.", .spotifyAccessibilityHint: "Notchwise ha bisogno di Accessibilità per leggere l’app Spotify.", .restartSpotify: "Riavvia Spotify", .restartSpotifyHint: "Spotify deve riavviarsi una volta perché Notchwise possa leggerlo. Il brano in riproduzione riprende da dove era rimasto.",
            .privatePlaylistTracks: "Spotify condivide solo i brani delle playlist pubbliche. Riproducila da qui o aprila in Spotify per vederli.",
            .rename: "Rinomina", .privatePlaylist: "Playlist privata", .privatePlaylistHint: "Spotify mostra solo i nomi delle playlist pubbliche. Fai clic destro per rinominarla o rendila pubblica in Spotify.", .spotifyControlHint: "Consenti a Notchwise di controllare Spotify per avviare le playlist da qui.",
            .date: "Data", .worldClock: "Orologio mondiale", .aiSpend: "Spesa IA", .editWidget: "Modifica widget", .width: "Larghezza", .height: "Altezza", .timeZone: "Fuso orario", .nothingCopied: "Ancora nulla di copiato", .emptyNote: "Nota vuota",
            .smallIsland: "Piccola",
            .liquidGlassHint: "L’isola aperta curva ciò che c’è dietro, come il vetro. Consenti la registrazione dello schermo per vedere le tue finestre attraverso di essa.",
            .albumArt: "Copertina dell’album",
            .albumArtHint: "Mentre suona un brano, dopo un attimo la sua copertina occupa la schermata di blocco.",
            .albumArtOff: "Disattivata", .albumArtBlurred: "Sfocata", .albumArtFullScreen: "A tutto schermo",
            .lockLyrics: "Testo",
            .lockLyricsHint: "Il testo del brano si illumina accanto alla copertina. Usa i testi dell’isola.",
            .glassClock: "Orologio in Liquid Glass",
            .clockFont: "Font dell’orologio", .roundedFont: "Arrotondato",
            .widgets: "Widget",
            .widgetsHint: "Meteo, batteria, cuffie, Full immersion e le attività dell’isola sotto l’orologio.",
            .preview: "Anteprima schermata di blocco…",
            .previewHint: "Anteprima della schermata di blocco · fai clic ovunque o premi Esc per uscire",
            .weather: "Meteo",
            .weatherHint: "La temperatura locale sulla schermata di blocco, da Open-Meteo. Viene inviato solo il luogo.",
            .weatherPlace: "Luogo", .currentLocation: "Posizione attuale", .city: "Città",
            .cityPlaceholder: "Nome della città",
            .locationDenied: "L’accesso alla posizione è disattivato per Notchwise. Consentilo in Impostazioni di Sistema o scegli una città.",
            .fahrenheit: "Fahrenheit",
            .focus: "Full immersion", .on: "Attiva", .off: "Disattiva",
            .equalizer: "Equalizzatore",
            .equalizerHint: "Modella il suono di questa app con cinque bande. Cambia solo l’app che regoli.",
            .equalizerUnavailable: "L’equalizzatore richiede macOS 14.2 o versioni successive.",
            .reset: "Ripristina",
            .welcome: "Benvenuto in Notchwise", .getStarted: "Inizia",
            .weatherStepTitle: "Il meteo a colpo d’occhio",
            .weatherStepSubtitle: "Notchwise può usare la tua posizione per mostrare il meteo locale sulla schermata di blocco.",
            .allow: "Consenti", .notNow: "Non ora",
            .lockStepTitle: "La tua schermata di blocco, reinventata",
            .lockStepSubtitle: "La tua musica, un orologio in Liquid Glass e testi che si illuminano, prima di accedere.",
            .continueAction: "Continua",
            .allSet: "È tutto pronto",
            .allSetSubtitle: "Passa sull’isola quando vuoi. Notchwise vive nella barra dei menu.",
            .openSettings: "Apri Impostazioni", .done: "Fine",
        ],
        .ja: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Spotifyのプレイリストのリンクをペースト", .playlistHint: "Spotifyで「共有」›「プレイリストへのリンクをコピー」を選び、ここにペーストしてReturnキーを押します。",
            .library: "ライブラリ", .lyricsTitle: "歌詞", .searchSongs: "検索", .playlists: "プレイリスト", .connectSpotify: "Spotifyに接続", .connectingSpotify: "ブラウザで完了してください…", .spotifySteps: "Spotifyの開発者サイトでアプリを作成し、このアドレスをリダイレクトURIとして追加して、そのClient IDをここに貼り付けてください。一度だけ必要です。", .clientID: "Client ID", .copyAddress: "コピー", .openDashboard: "Spotify Developerを開く", .disconnect: "接続解除", .spotifyFailed: "Spotifyに接続できませんでした。Client IDとリダイレクトアドレスを確認して、もう一度お試しください。",
            .fullScreenPlayer: "フルスクリーンプレーヤー", .playerHint: "どこかをクリックするかEscキーで終了",
            .greetingMorning: "おはようございます", .greetingAfternoon: "こんにちは", .greetingEvening: "こんばんは", .upNext: "次の予定", .freeToday: "今日の予定はこれで終わり",
            .editHome: "ホームを編集", .addWidget: "ウィジェットを追加", .clock: "時計", .shortcuts: "ショートカット", .vitals: "Mac", .resize: "サイズ変更", .remove: "削除", .resetLayout: "リセット", .showsWhenRunning: "使用中に表示",
            .yourLibrary: "ライブラリ", .importLibrary: "Spotify から読み込む", .importLibraryHint: "Spotify アプリのすべてのプレイリストとアルバムを、非公開のものも含めて取り込みます。", .readingSpotify: "Spotify を読み込み中…", .loadSongs: "Spotify から曲を読み込む", .loadSongsHint: "Spotify は非公開プレイリストの曲をオンラインで公開しないため、Notchwise が Spotify アプリから読み取ります。", .spotifyAccessibilityHint: "Spotify アプリを読み取るには、Notchwise にアクセシビリティの許可が必要です。", .restartSpotify: "Spotify を再起動", .restartSpotifyHint: "Notchwise が読み取るには、Spotify を一度再起動する必要があります。再生中の曲は続きから再生されます。",
            .privatePlaylistTracks: "Spotify は公開プレイリストの曲だけを共有します。ここから再生するか、Spotify で開いて曲を確認してください。",
            .rename: "名前を変更", .privatePlaylist: "非公開のプレイリスト", .privatePlaylistHint: "Spotify は公開プレイリストの名前だけを共有します。右クリックで名前を変更するか、Spotify で公開してください。", .spotifyControlHint: "ここからプレイリストを再生するには、Notchwise に Spotify の操作を許可してください。",
            .date: "日付", .worldClock: "世界時計", .aiSpend: "AI の利用額", .editWidget: "ウィジェットを編集", .width: "幅", .height: "高さ", .timeZone: "時間帯", .nothingCopied: "まだ何もコピーされていません", .emptyNote: "空のメモ",
            .smallIsland: "小",
            .liquidGlassHint: "開いたアイランドが背後をガラスのように屈折させます。ウインドウを透かして見るには画面収録を許可してください。",
            .albumArt: "アルバムアートワーク",
            .albumArtHint: "曲の再生中、少しするとそのアートワークがロック画面いっぱいに表示されます。",
            .albumArtOff: "オフ", .albumArtBlurred: "ぼかし", .albumArtFullScreen: "フルスクリーン",
            .lockLyrics: "歌詞",
            .lockLyricsHint: "アートワークの横で歌詞が光ります。アイランドの歌詞を使います。",
            .glassClock: "Liquid Glassの時計",
            .clockFont: "時計のフォント", .roundedFont: "丸ゴシック",
            .widgets: "ウィジェット",
            .widgetsHint: "時計の下に天気、バッテリー、ヘッドフォン、集中モード、アイランドのアクティビティを表示します。",
            .preview: "ロック画面をプレビュー…",
            .previewHint: "ロック画面のプレビュー · どこかをクリックするかEscキーで終了",
            .weather: "天気",
            .weatherHint: "Open-Meteoによる現地の気温をロック画面に表示します。送信されるのは場所だけです。",
            .weatherPlace: "場所", .currentLocation: "現在地", .city: "都市",
            .cityPlaceholder: "都市名",
            .locationDenied: "Notchwiseの位置情報へのアクセスがオフです。システム設定で許可するか、都市を選んでください。",
            .fahrenheit: "華氏",
            .focus: "集中モード", .on: "オン", .off: "オフ",
            .equalizer: "イコライザ",
            .equalizerHint: "5つの帯域でこのアプリの音を調整します。変わるのは調整したアプリだけです。",
            .equalizerUnavailable: "イコライザにはmacOS 14.2以降が必要です。",
            .reset: "リセット",
            .welcome: "Notchwiseへようこそ", .getStarted: "はじめる",
            .weatherStepTitle: "天気をひと目で",
            .weatherStepSubtitle: "Notchwiseは位置情報を使って、ロック画面に現地の天気を表示できます。",
            .allow: "許可", .notNow: "今はしない",
            .lockStepTitle: "生まれ変わったロック画面",
            .lockStepSubtitle: "サインイン前から、音楽、Liquid Glassの時計、光る歌詞を。",
            .continueAction: "続ける",
            .allSet: "準備ができました",
            .allSetSubtitle: "いつでもアイランドにポインタを重ねてください。Notchwiseはメニューバーにいます。",
            .openSettings: "設定を開く", .done: "完了",
        ],
        .ko: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "Spotify 플레이리스트 링크 붙여넣기", .playlistHint: "Spotify에서 공유 › 플레이리스트 링크 복사를 선택한 다음 여기에 붙여 넣고 Return 키를 누르십시오.",
            .library: "보관함", .lyricsTitle: "가사", .searchSongs: "검색", .playlists: "플레이리스트", .connectSpotify: "Spotify 연결", .connectingSpotify: "브라우저에서 완료하십시오…", .spotifySteps: "Spotify 개발자 사이트에서 앱을 만들고 이 주소를 리디렉션 URI로 추가한 다음 Client ID를 여기에 붙여 넣으십시오. 한 번만 하면 됩니다.", .clientID: "Client ID", .copyAddress: "복사", .openDashboard: "Spotify Developer 열기", .disconnect: "연결 해제", .spotifyFailed: "Spotify가 연결되지 않았습니다. Client ID와 리디렉션 주소를 확인한 후 다시 시도하십시오.",
            .fullScreenPlayer: "전체 화면 플레이어", .playerHint: "아무 곳이나 클릭하거나 Esc를 눌러 종료",
            .greetingMorning: "좋은 아침이에요", .greetingAfternoon: "좋은 오후예요", .greetingEvening: "좋은 저녁이에요", .upNext: "다음 일정", .freeToday: "오늘 남은 일정 없음",
            .editHome: "홈 편집", .addWidget: "위젯 추가", .clock: "시계", .shortcuts: "단축키", .vitals: "Mac", .resize: "크기 조절", .remove: "제거", .resetLayout: "재설정", .showsWhenRunning: "사용 중에 표시",
            .yourLibrary: "내 라이브러리", .importLibrary: "Spotify에서 가져오기", .importLibraryHint: "Spotify 앱의 모든 플레이리스트와 앨범을 비공개 항목까지 가져옵니다.", .readingSpotify: "Spotify 읽는 중…", .loadSongs: "Spotify에서 곡 불러오기", .loadSongsHint: "Spotify는 비공개 플레이리스트의 곡을 온라인에 공유하지 않으므로 Notchwise가 Spotify 앱에서 읽어 옵니다.", .spotifyAccessibilityHint: "Spotify 앱을 읽으려면 Notchwise에 손쉬운 사용 권한이 필요합니다.", .restartSpotify: "Spotify 다시 시작", .restartSpotifyHint: "Notchwise가 읽으려면 Spotify를 한 번 다시 시작해야 합니다. 재생 중인 곡은 멈춘 곳부터 이어집니다.",
            .privatePlaylistTracks: "Spotify는 공개 플레이리스트의 곡만 공유합니다. 여기서 재생하거나 Spotify에서 열어 곡을 확인하세요.",
            .rename: "이름 변경", .privatePlaylist: "비공개 플레이리스트", .privatePlaylistHint: "Spotify는 공개 플레이리스트의 이름만 알려 줍니다. 오른쪽 클릭으로 이름을 바꾸거나 Spotify에서 공개로 설정하세요.", .spotifyControlHint: "여기서 플레이리스트를 재생하려면 Notchwise가 Spotify를 제어하도록 허용하세요.",
            .date: "날짜", .worldClock: "세계 시계", .aiSpend: "AI 사용액", .editWidget: "위젯 편집", .width: "너비", .height: "높이", .timeZone: "시간대", .nothingCopied: "아직 복사한 항목 없음", .emptyNote: "빈 메모",
            .smallIsland: "작게",
            .liquidGlassHint: "열린 아일랜드가 뒤에 있는 것을 유리처럼 굴절시킵니다. 윈도우가 비쳐 보이게 하려면 화면 기록을 허용하십시오.",
            .albumArt: "앨범 아트",
            .albumArtHint: "노래가 재생되는 동안 잠시 후 앨범 아트가 잠금 화면을 채웁니다.",
            .albumArtOff: "끔", .albumArtBlurred: "흐리게", .albumArtFullScreen: "전체 화면",
            .lockLyrics: "가사",
            .lockLyricsHint: "앨범 아트 옆에서 가사가 빛납니다. 아일랜드의 가사를 사용합니다.",
            .glassClock: "Liquid Glass 시계",
            .clockFont: "시계 서체", .roundedFont: "둥근 서체",
            .widgets: "위젯",
            .widgetsHint: "시계 아래에 날씨, 배터리, 헤드폰, 집중 모드 및 아일랜드의 활동을 표시합니다.",
            .preview: "잠금 화면 미리보기…",
            .previewHint: "잠금 화면 미리보기 · 아무 곳이나 클릭하거나 Esc를 눌러 종료",
            .weather: "날씨",
            .weatherHint: "Open-Meteo의 현지 기온을 잠금 화면에 표시합니다. 위치만 전송됩니다.",
            .weatherPlace: "장소", .currentLocation: "현재 위치", .city: "도시",
            .cityPlaceholder: "도시 이름",
            .locationDenied: "Notchwise의 위치 접근이 꺼져 있습니다. 시스템 설정에서 허용하거나 도시를 선택하십시오.",
            .fahrenheit: "화씨",
            .focus: "집중 모드", .on: "켬", .off: "끔",
            .equalizer: "이퀄라이저",
            .equalizerHint: "다섯 개 대역으로 이 앱의 사운드를 조절합니다. 조절한 앱만 바뀝니다.",
            .equalizerUnavailable: "이퀄라이저를 사용하려면 macOS 14.2 이상이 필요합니다.",
            .reset: "재설정",
            .welcome: "Notchwise에 오신 것을 환영합니다", .getStarted: "시작하기",
            .weatherStepTitle: "한눈에 보는 날씨",
            .weatherStepSubtitle: "Notchwise는 위치를 사용해 잠금 화면에 현지 날씨를 표시할 수 있습니다.",
            .allow: "허용", .notNow: "나중에",
            .lockStepTitle: "새롭게 바뀐 잠금 화면",
            .lockStepSubtitle: "로그인하기 전부터 음악, Liquid Glass 시계, 빛나는 가사를.",
            .continueAction: "계속",
            .allSet: "모두 준비되었습니다",
            .allSetSubtitle: "언제든지 아일랜드 위로 포인터를 가져가십시오. Notchwise는 메뉴 막대에 있습니다.",
            .openSettings: "설정 열기", .done: "완료",
        ],
        .zhHans: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "粘贴 Spotify 播放列表链接", .playlistHint: "在 Spotify 中选取“分享”›“复制播放列表链接”，粘贴到这里并按下 Return 键。",
            .library: "资料库", .lyricsTitle: "歌词", .searchSongs: "搜索", .playlists: "播放列表", .connectSpotify: "连接 Spotify", .connectingSpotify: "请在浏览器中完成…", .spotifySteps: "在 Spotify 开发者网站创建一个 App，将此地址添加为重定向 URI，然后将其 Client ID 粘贴到这里。只需操作一次。", .clientID: "Client ID", .copyAddress: "拷贝", .openDashboard: "打开 Spotify Developer", .disconnect: "断开连接", .spotifyFailed: "Spotify 未能连接。请检查 Client ID 和重定向地址，然后重试。",
            .fullScreenPlayer: "全屏播放器", .playerHint: "点按任意位置或按 Esc 键退出",
            .greetingMorning: "早上好", .greetingAfternoon: "下午好", .greetingEvening: "晚上好", .upNext: "接下来", .freeToday: "今天没有其他日程",
            .editHome: "编辑主页", .addWidget: "添加小组件", .clock: "时钟", .shortcuts: "快捷操作", .vitals: "Mac", .resize: "调整大小", .remove: "移除", .resetLayout: "还原", .showsWhenRunning: "使用时显示",
            .yourLibrary: "你的资料库", .importLibrary: "从 Spotify 导入", .importLibraryHint: "从 Spotify 应用导入所有播放列表和专辑，包括私密的。", .readingSpotify: "正在读取 Spotify…", .loadSongs: "从 Spotify 载入歌曲", .loadSongsHint: "Spotify 不会在线公开私密播放列表的歌曲，因此 Notchwise 从 Spotify 应用中读取。", .spotifyAccessibilityHint: "Notchwise 需要“辅助功能”权限才能读取 Spotify App。", .restartSpotify: "重新启动 Spotify", .restartSpotifyHint: "Spotify 需要重新启动一次，Notchwise 才能读取它。正在播放的歌曲会从中断处继续。",
            .privatePlaylistTracks: "Spotify 只共享公开歌单中的歌曲。可以在这里播放，或在 Spotify 中打开查看歌曲。",
            .rename: "重命名", .privatePlaylist: "私密歌单", .privatePlaylistHint: "Spotify 只提供公开歌单的名称。右键点按即可重命名，或在 Spotify 中将其设为公开。", .spotifyControlHint: "允许 Notchwise 控制 Spotify，以便从这里播放歌单。",
            .date: "日期", .worldClock: "世界时钟", .aiSpend: "AI 花费", .editWidget: "编辑小组件", .width: "宽度", .height: "高度", .timeZone: "时区", .nothingCopied: "尚未拷贝任何内容", .emptyNote: "空白备忘录",
            .smallIsland: "小",
            .liquidGlassHint: "展开的灵动岛会像玻璃一样折射其后的内容。允许“录屏”即可透过它看到你的窗口。",
            .albumArt: "专辑插图",
            .albumArtHint: "播放歌曲时，片刻后其封面会铺满锁定屏幕。",
            .albumArtOff: "关闭", .albumArtBlurred: "模糊", .albumArtFullScreen: "全屏",
            .lockLyrics: "歌词",
            .lockLyricsHint: "歌词会在封面旁亮起。使用灵动岛的歌词。",
            .glassClock: "Liquid Glass 时钟",
            .clockFont: "时钟字体", .roundedFont: "圆体",
            .widgets: "小组件",
            .widgetsHint: "在时钟下方显示天气、电池、耳机、专注模式和灵动岛的活动。",
            .preview: "预览锁定屏幕…",
            .previewHint: "锁定屏幕预览 · 点按任意位置或按 Esc 键退出",
            .weather: "天气",
            .weatherHint: "在锁定屏幕上显示来自 Open-Meteo 的本地气温。只会发送位置。",
            .weatherPlace: "地点", .currentLocation: "当前位置", .city: "城市",
            .cityPlaceholder: "城市名称",
            .locationDenied: "Notchwise 的定位访问已关闭。请在“系统设置”中允许，或选择一个城市。",
            .fahrenheit: "华氏度",
            .focus: "专注模式", .on: "开", .off: "关",
            .equalizer: "均衡器",
            .equalizerHint: "用五个频段调整此 App 的声音。只有你调整的 App 会改变。",
            .equalizerUnavailable: "均衡器需要 macOS 14.2 或更高版本。",
            .reset: "复位",
            .welcome: "欢迎使用 Notchwise", .getStarted: "开始使用",
            .weatherStepTitle: "天气一目了然",
            .weatherStepSubtitle: "Notchwise 可使用你的位置在锁定屏幕上显示本地天气。",
            .allow: "允许", .notNow: "以后",
            .lockStepTitle: "焕然一新的锁定屏幕",
            .lockStepSubtitle: "登录之前，就有你的音乐、Liquid Glass 时钟和会亮起的歌词。",
            .continueAction: "继续",
            .allSet: "一切就绪",
            .allSetSubtitle: "随时将指针移到灵动岛上。Notchwise 就在菜单栏中。",
            .openSettings: "打开设置", .done: "完成",
        ],
        .zhTW: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "貼上 Spotify 播放列表連結", .playlistHint: "在 Spotify 中選擇「分享」›「拷貝播放列表連結」，貼到這裡並按下 Return 鍵。",
            .library: "資料庫", .lyricsTitle: "歌詞", .searchSongs: "搜尋", .playlists: "播放列表", .connectSpotify: "連接 Spotify", .connectingSpotify: "請在瀏覽器中完成⋯", .spotifySteps: "在 Spotify 開發者網站建立 App，將此位址加入為重新導向 URI，然後將其 Client ID 貼到這裡。只需做一次。", .clientID: "Client ID", .copyAddress: "拷貝", .openDashboard: "打開 Spotify Developer", .disconnect: "中斷連接", .spotifyFailed: "Spotify 未能連接。請檢查 Client ID 和重新導向位址，然後再試一次。",
            .fullScreenPlayer: "全螢幕播放器", .playerHint: "按一下任意位置或按 Esc 鍵離開",
            .greetingMorning: "早安", .greetingAfternoon: "午安", .greetingEvening: "晚上好", .upNext: "接下來", .freeToday: "今天沒有其他行程",
            .editHome: "編輯主畫面", .addWidget: "加入小工具", .clock: "時鐘", .shortcuts: "快速操作", .vitals: "Mac", .resize: "調整大小", .remove: "移除", .resetLayout: "重置", .showsWhenRunning: "使用時顯示",
            .yourLibrary: "你的資料庫", .importLibrary: "從 Spotify 匯入", .importLibraryHint: "從 Spotify App 匯入所有播放清單和專輯，包括私人的。", .readingSpotify: "正在讀取 Spotify…", .loadSongs: "從 Spotify 載入歌曲", .loadSongsHint: "Spotify 不會在網上公開私人播放清單的歌曲，因此 Notchwise 會從 Spotify App 讀取。", .spotifyAccessibilityHint: "Notchwise 需要「輔助使用」權限才能讀取 Spotify App。", .restartSpotify: "重新啟動 Spotify", .restartSpotifyHint: "Spotify 需要重新啟動一次，Notchwise 才能讀取。正在播放的歌曲會從中斷處繼續。",
            .privatePlaylistTracks: "Spotify 只分享公開播放清單中的歌曲。可在這裡播放，或在 Spotify 中打開查看歌曲。",
            .rename: "重新命名", .privatePlaylist: "私人播放清單", .privatePlaylistHint: "Spotify 只提供公開播放清單的名稱。按右鍵即可重新命名，或在 Spotify 中將其設為公開。", .spotifyControlHint: "允許 Notchwise 控制 Spotify，即可從這裡播放播放清單。",
            .date: "日期", .worldClock: "世界時鐘", .aiSpend: "AI 花費", .editWidget: "編輯小工具", .width: "寬度", .height: "高度", .timeZone: "時區", .nothingCopied: "尚未拷貝任何內容", .emptyNote: "空白備忘錄",
            .smallIsland: "小",
            .liquidGlassHint: "展開的動態島會像玻璃一樣折射後方的內容。允許「螢幕錄製」即可透過它看到你的視窗。",
            .albumArt: "專輯插圖",
            .albumArtHint: "播放歌曲時，片刻後其封面會佔滿鎖定畫面。",
            .albumArtOff: "關閉", .albumArtBlurred: "模糊", .albumArtFullScreen: "全螢幕",
            .lockLyrics: "歌詞",
            .lockLyricsHint: "歌詞會在封面旁亮起。使用動態島的歌詞。",
            .glassClock: "Liquid Glass 時鐘",
            .clockFont: "時鐘字體", .roundedFont: "圓體",
            .widgets: "小工具",
            .widgetsHint: "在時鐘下方顯示天氣、電池、耳機、專注模式和動態島的活動。",
            .preview: "預覽鎖定畫面⋯",
            .previewHint: "鎖定畫面預覽 · 按一下任意位置或按 Esc 鍵離開",
            .weather: "天氣",
            .weatherHint: "在鎖定畫面上顯示來自 Open-Meteo 的本地氣溫。只會傳送位置。",
            .weatherPlace: "地點", .currentLocation: "目前位置", .city: "城市",
            .cityPlaceholder: "城市名稱",
            .locationDenied: "Notchwise 的定位取用權限已關閉。請在「系統設定」中允許，或選擇一個城市。",
            .fahrenheit: "華氏",
            .focus: "專注模式", .on: "開啟", .off: "關閉",
            .equalizer: "等化器",
            .equalizerHint: "用五個頻段調整此 App 的聲音。只有你調整的 App 會改變。",
            .equalizerUnavailable: "等化器需要 macOS 14.2 或以上版本。",
            .reset: "重置",
            .welcome: "歡迎使用 Notchwise", .getStarted: "開始使用",
            .weatherStepTitle: "天氣一目了然",
            .weatherStepSubtitle: "Notchwise 可使用你的位置在鎖定畫面上顯示本地天氣。",
            .allow: "允許", .notNow: "稍後",
            .lockStepTitle: "煥然一新的鎖定畫面",
            .lockStepSubtitle: "登入之前，就有你的音樂、Liquid Glass 時鐘和會亮起的歌詞。",
            .continueAction: "繼續",
            .allSet: "一切就緒",
            .allSetSubtitle: "隨時將指標移到動態島上。Notchwise 就在選單列中。",
            .openSettings: "打開設定", .done: "完成",
        ],
        .zhHK: [
            .liquidGlass: "Liquid Glass",
            .addPlaylist: "貼上 Spotify 播放列表連結", .playlistHint: "在 Spotify 中選擇「分享」›「拷貝播放列表連結」，貼到這裡並按下 Return 鍵。",
            .library: "資料庫", .lyricsTitle: "歌詞", .searchSongs: "搜尋", .playlists: "播放列表", .connectSpotify: "連接 Spotify", .connectingSpotify: "請在瀏覽器中完成⋯", .spotifySteps: "在 Spotify 開發者網站建立 App，將此位址加入為重新導向 URI，然後將其 Client ID 貼到這裡。只需做一次。", .clientID: "Client ID", .copyAddress: "拷貝", .openDashboard: "打開 Spotify Developer", .disconnect: "中斷連接", .spotifyFailed: "Spotify 未能連接。請檢查 Client ID 和重新導向位址，然後再試一次。",
            .fullScreenPlayer: "全螢幕播放器", .playerHint: "按一下任何位置或按 Esc 鍵離開",
            .greetingMorning: "早晨", .greetingAfternoon: "午安", .greetingEvening: "晚上好", .upNext: "接下來", .freeToday: "今日沒有其他行程",
            .editHome: "編輯主畫面", .addWidget: "加入小工具", .clock: "時鐘", .shortcuts: "快速操作", .vitals: "Mac", .resize: "調整大小", .remove: "移除", .resetLayout: "重置", .showsWhenRunning: "使用時顯示",
            .yourLibrary: "你的資料庫", .importLibrary: "從 Spotify 匯入", .importLibraryHint: "從 Spotify App 匯入所有播放清單和專輯，包括私人的。", .readingSpotify: "正在讀取 Spotify…", .loadSongs: "從 Spotify 載入歌曲", .loadSongsHint: "Spotify 不會在網上公開私人播放清單的歌曲，因此 Notchwise 會從 Spotify App 讀取。", .spotifyAccessibilityHint: "Notchwise 需要「輔助使用」權限才能讀取 Spotify App。", .restartSpotify: "重新啟動 Spotify", .restartSpotifyHint: "Spotify 需要重新啟動一次，Notchwise 才能讀取。正在播放的歌曲會從中斷處繼續。",
            .privatePlaylistTracks: "Spotify 只分享公開播放清單中的歌曲。可在這裡播放，或在 Spotify 中打開查看歌曲。",
            .rename: "重新命名", .privatePlaylist: "私人播放清單", .privatePlaylistHint: "Spotify 只提供公開播放清單的名稱。按右鍵即可重新命名，或在 Spotify 中將其設為公開。", .spotifyControlHint: "允許 Notchwise 控制 Spotify，即可從這裡播放播放清單。",
            .date: "日期", .worldClock: "世界時鐘", .aiSpend: "AI 花費", .editWidget: "編輯小工具", .width: "寬度", .height: "高度", .timeZone: "時區", .nothingCopied: "尚未拷貝任何內容", .emptyNote: "空白備忘錄",
            .smallIsland: "小",
            .liquidGlassHint: "展開的動態島會像玻璃一樣折射後方的內容。允許「螢幕錄影」即可透過它看到你的視窗。",
            .albumArt: "專輯插圖",
            .albumArtHint: "播放歌曲時，片刻後其封面會佔滿鎖定畫面。",
            .albumArtOff: "關閉", .albumArtBlurred: "模糊", .albumArtFullScreen: "全螢幕",
            .lockLyrics: "歌詞",
            .lockLyricsHint: "歌詞會在封面旁亮起。使用動態島的歌詞。",
            .glassClock: "Liquid Glass 時鐘",
            .clockFont: "時鐘字體", .roundedFont: "圓體",
            .widgets: "小工具",
            .widgetsHint: "在時鐘下方顯示天氣、電池、耳機、專注模式和動態島的活動。",
            .preview: "預覽鎖定畫面⋯",
            .previewHint: "鎖定畫面預覽 · 按一下任何位置或按 Esc 鍵離開",
            .weather: "天氣",
            .weatherHint: "在鎖定畫面上顯示來自 Open-Meteo 的本地氣溫。只會傳送位置。",
            .weatherPlace: "地點", .currentLocation: "目前位置", .city: "城市",
            .cityPlaceholder: "城市名稱",
            .locationDenied: "Notchwise 的定位存取權已關閉。請在「系統設定」中允許，或選擇一個城市。",
            .fahrenheit: "華氏",
            .focus: "專注模式", .on: "開啟", .off: "關閉",
            .equalizer: "等化器",
            .equalizerHint: "用五個頻段調整此 App 的聲音。只有你調整的 App 會改變。",
            .equalizerUnavailable: "等化器需要 macOS 14.2 或以上版本。",
            .reset: "重設",
            .welcome: "歡迎使用 Notchwise", .getStarted: "開始使用",
            .weatherStepTitle: "天氣一目了然",
            .weatherStepSubtitle: "Notchwise 可使用你的位置在鎖定畫面上顯示本地天氣。",
            .allow: "允許", .notNow: "稍後",
            .lockStepTitle: "煥然一新的鎖定畫面",
            .lockStepSubtitle: "登入之前，就有你的音樂、Liquid Glass 時鐘和會亮起的歌詞。",
            .continueAction: "繼續",
            .allSet: "一切就緒",
            .allSetSubtitle: "隨時將指標移到動態島上。Notchwise 就在選單列中。",
            .openSettings: "打開設定", .done: "完成",
        ],
    ]
}

extension FeatureStrings {
    static func notchExtras(_ language: AppLanguage) -> NotchExtrasStrings {
        NotchExtrasStrings(NotchExtrasStrings.tables[language] ?? [:], fallback: NotchExtrasStrings.tables[.enUS] ?? [:])
    }
}
