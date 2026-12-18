// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Everything the app does, in the island: the list of every control and
/// the widget that holds any mix of them.
struct NotchPiecesStrings {
    enum Key: String, CaseIterable {
        case search, levels, readings, actions, windows, media, pages, features, settings
        case addToHome, addedToHome, confirmAgain, mix, mixHint, choosePieces, noResults, fullPanel, emptyMix
        case moveEarlier, moveLater
    }

    let search, levels, readings, actions, windows, media, pages, features, settings: String
    let addToHome, addedToHome, confirmAgain, mix, mixHint, choosePieces, noResults, fullPanel, emptyMix: String
    let moveEarlier, moveLater: String

    /// Each text from the language's table, or the English one where it has none.
    init(_ table: [Key: String], fallback: [Key: String]) {
        func text(_ key: Key) -> String { table[key] ?? fallback[key] ?? "" }
        search = text(.search)
        levels = text(.levels)
        readings = text(.readings)
        actions = text(.actions)
        windows = text(.windows)
        media = text(.media)
        pages = text(.pages)
        features = text(.features)
        settings = text(.settings)
        addToHome = text(.addToHome)
        addedToHome = text(.addedToHome)
        confirmAgain = text(.confirmAgain)
        mix = text(.mix)
        mixHint = text(.mixHint)
        choosePieces = text(.choosePieces)
        noResults = text(.noResults)
        fullPanel = text(.fullPanel)
        emptyMix = text(.emptyMix)
        moveEarlier = text(.moveEarlier)
        moveLater = text(.moveLater)
    }

    static let tables: [AppLanguage: [Key: String]] = [
        .enUS: [
            .search: "Search every control", .levels: "Levels", .readings: "Readings", .actions: "Actions",
            .windows: "Windows", .media: "Media", .pages: "Pages", .features: "Features", .settings: "Settings",
            .addToHome: "Add to Home", .addedToHome: "Added to Home", .confirmAgain: "Click again to confirm",
            .mix: "Mix", .mixHint: "Any controls, switches and readings, together",
            .choosePieces: "What it holds", .noResults: "Nothing matches", .fullPanel: "Full panel",
            .emptyMix: "Edit Home and choose what this widget holds", .moveEarlier: "Move earlier", .moveLater: "Move later",
        ],
        .ptBR: [
            .search: "Buscar todos os controles", .levels: "Níveis", .readings: "Leituras", .actions: "Ações",
            .windows: "Janelas", .media: "Mídia", .pages: "Páginas", .features: "Recursos", .settings: "Ajustes",
            .addToHome: "Adicionar ao início", .addedToHome: "Adicionado ao início", .confirmAgain: "Clique de novo para confirmar",
            .mix: "Mix", .mixHint: "Quaisquer controles, chaves e leituras, juntos",
            .choosePieces: "O que ele mostra", .noResults: "Nada encontrado", .fullPanel: "Painel completo",
            .emptyMix: "Edite o início e escolha o que este widget mostra", .moveEarlier: "Mover para antes", .moveLater: "Mover para depois",
        ],
        .tr: [
            .search: "Tüm denetimlerde ara", .levels: "Düzeyler", .readings: "Değerler", .actions: "Eylemler",
            .windows: "Pencereler", .media: "Medya", .pages: "Sayfalar", .features: "Özellikler", .settings: "Ayarlar",
            .addToHome: "Ana sayfaya ekle", .addedToHome: "Ana sayfaya eklendi", .confirmAgain: "Onaylamak için yeniden tıklayın",
            .mix: "Karışım", .mixHint: "İstediğiniz denetimler, anahtarlar ve değerler bir arada",
            .choosePieces: "İçindekiler", .noResults: "Eşleşen yok", .fullPanel: "Tam panel",
            .emptyMix: "Ana sayfayı düzenleyip bu widget'ın içeriğini seçin", .moveEarlier: "Öne al", .moveLater: "Sona al",
        ],
        .ru: [
            .search: "Поиск по всем элементам", .levels: "Уровни", .readings: "Показатели", .actions: "Действия",
            .windows: "Окна", .media: "Медиа", .pages: "Страницы", .features: "Функции", .settings: "Настройки",
            .addToHome: "Добавить на главную", .addedToHome: "Добавлено на главную", .confirmAgain: "Нажмите ещё раз для подтверждения",
            .mix: "Микс", .mixHint: "Любые элементы, переключатели и показатели вместе",
            .choosePieces: "Содержимое", .noResults: "Ничего не найдено", .fullPanel: "Полная панель",
            .emptyMix: "Измените главную и выберите содержимое виджета", .moveEarlier: "Переместить раньше", .moveLater: "Переместить позже",
        ],
        .es: [
            .search: "Buscar todos los controles", .levels: "Niveles", .readings: "Lecturas", .actions: "Acciones",
            .windows: "Ventanas", .media: "Multimedia", .pages: "Páginas", .features: "Funciones", .settings: "Ajustes",
            .addToHome: "Añadir al inicio", .addedToHome: "Añadido al inicio", .confirmAgain: "Haz clic otra vez para confirmar",
            .mix: "Mezcla", .mixHint: "Cualquier control, interruptor y lectura, juntos",
            .choosePieces: "Qué contiene", .noResults: "Nada coincide", .fullPanel: "Panel completo",
            .emptyMix: "Edita el inicio y elige qué contiene este widget", .moveEarlier: "Mover antes", .moveLater: "Mover después",
        ],
        .sk: [
            .search: "Hľadať vo všetkých ovládačoch", .levels: "Úrovne", .readings: "Údaje", .actions: "Akcie",
            .windows: "Okná", .media: "Médiá", .pages: "Stránky", .features: "Funkcie", .settings: "Nastavenia",
            .addToHome: "Pridať na domov", .addedToHome: "Pridané na domov", .confirmAgain: "Potvrďte ďalším kliknutím",
            .mix: "Mix", .mixHint: "Ľubovoľné ovládače, prepínače a údaje spolu",
            .choosePieces: "Obsah", .noResults: "Nič sa nenašlo", .fullPanel: "Celý panel",
            .emptyMix: "Upravte domov a vyberte obsah tohto widgetu", .moveEarlier: "Posunúť dopredu", .moveLater: "Posunúť dozadu",
        ],
        .de: [
            .search: "Alle Steuerelemente durchsuchen", .levels: "Pegel", .readings: "Werte", .actions: "Aktionen",
            .windows: "Fenster", .media: "Medien", .pages: "Seiten", .features: "Funktionen", .settings: "Einstellungen",
            .addToHome: "Zum Start hinzufügen", .addedToHome: "Zum Start hinzugefügt", .confirmAgain: "Zum Bestätigen erneut klicken",
            .mix: "Mix", .mixHint: "Beliebige Regler, Schalter und Werte zusammen",
            .choosePieces: "Inhalt", .noResults: "Keine Treffer", .fullPanel: "Ganzes Panel",
            .emptyMix: "Start bearbeiten und den Inhalt dieses Widgets wählen", .moveEarlier: "Nach vorn", .moveLater: "Nach hinten",
        ],
        .fr: [
            .search: "Rechercher toutes les commandes", .levels: "Niveaux", .readings: "Mesures", .actions: "Actions",
            .windows: "Fenêtres", .media: "Médias", .pages: "Pages", .features: "Fonctions", .settings: "Réglages",
            .addToHome: "Ajouter à l’accueil", .addedToHome: "Ajouté à l’accueil", .confirmAgain: "Cliquez à nouveau pour confirmer",
            .mix: "Mix", .mixHint: "Commandes, interrupteurs et mesures, ensemble",
            .choosePieces: "Contenu", .noResults: "Aucun résultat", .fullPanel: "Panneau complet",
            .emptyMix: "Modifiez l’accueil et choisissez le contenu de ce widget", .moveEarlier: "Avancer", .moveLater: "Reculer",
        ],
        .it: [
            .search: "Cerca tra tutti i controlli", .levels: "Livelli", .readings: "Valori", .actions: "Azioni",
            .windows: "Finestre", .media: "Media", .pages: "Pagine", .features: "Funzioni", .settings: "Impostazioni",
            .addToHome: "Aggiungi alla home", .addedToHome: "Aggiunto alla home", .confirmAgain: "Fai clic di nuovo per confermare",
            .mix: "Mix", .mixHint: "Controlli, interruttori e valori qualsiasi, insieme",
            .choosePieces: "Contenuto", .noResults: "Nessun risultato", .fullPanel: "Pannello completo",
            .emptyMix: "Modifica la home e scegli il contenuto di questo widget", .moveEarlier: "Sposta prima", .moveLater: "Sposta dopo",
        ],
        .ja: [
            .search: "すべてのコントロールを検索", .levels: "レベル", .readings: "情報", .actions: "アクション",
            .windows: "ウインドウ", .media: "メディア", .pages: "ページ", .features: "機能", .settings: "設定",
            .addToHome: "ホームに追加", .addedToHome: "ホームに追加しました", .confirmAgain: "もう一度クリックして確定",
            .mix: "ミックス", .mixHint: "好きなコントロール、スイッチ、情報をひとまとめに",
            .choosePieces: "中身", .noResults: "見つかりません", .fullPanel: "フルパネル",
            .emptyMix: "ホームを編集して、このウィジェットの中身を選んでください", .moveEarlier: "前へ", .moveLater: "後ろへ",
        ],
        .ko: [
            .search: "모든 제어 검색", .levels: "레벨", .readings: "정보", .actions: "동작",
            .windows: "윈도우", .media: "미디어", .pages: "페이지", .features: "기능", .settings: "설정",
            .addToHome: "홈에 추가", .addedToHome: "홈에 추가됨", .confirmAgain: "확인하려면 다시 클릭",
            .mix: "믹스", .mixHint: "원하는 제어, 스위치, 정보를 한데 모아",
            .choosePieces: "구성", .noResults: "일치 항목 없음", .fullPanel: "전체 패널",
            .emptyMix: "홈을 편집해 이 위젯의 구성을 선택하세요", .moveEarlier: "앞으로", .moveLater: "뒤로",
        ],
        .uk: [
            .search: "Пошук серед усіх елементів", .levels: "Рівні", .readings: "Показники", .actions: "Дії",
            .windows: "Вікна", .media: "Медіа", .pages: "Сторінки", .features: "Функції", .settings: "Параметри",
            .addToHome: "Додати на головну", .addedToHome: "Додано на головну", .confirmAgain: "Натисніть ще раз для підтвердження",
            .mix: "Мікс", .mixHint: "Будь-які елементи, перемикачі й показники разом",
            .choosePieces: "Вміст", .noResults: "Нічого не знайдено", .fullPanel: "Повна панель",
            .emptyMix: "Змініть головну й виберіть вміст віджета", .moveEarlier: "Перемістити раніше", .moveLater: "Перемістити пізніше",
        ],
        .zhHans: [
            .search: "搜索所有控制", .levels: "调节", .readings: "信息", .actions: "操作",
            .windows: "窗口", .media: "媒体", .pages: "页面", .features: "功能", .settings: "设置",
            .addToHome: "添加到主页", .addedToHome: "已添加到主页", .confirmAgain: "再次点按以确认",
            .mix: "组合", .mixHint: "任意控制、开关和信息，放在一起",
            .choosePieces: "内容", .noResults: "无匹配项", .fullPanel: "完整面板",
            .emptyMix: "编辑主页并选择此小组件的内容", .moveEarlier: "前移", .moveLater: "后移",
        ],
        .zhTW: [
            .search: "搜尋所有控制項", .levels: "調整", .readings: "資訊", .actions: "動作",
            .windows: "視窗", .media: "媒體", .pages: "頁面", .features: "功能", .settings: "設定",
            .addToHome: "加入主頁", .addedToHome: "已加入主頁", .confirmAgain: "再按一次以確認",
            .mix: "組合", .mixHint: "任意控制項、開關和資訊，放在一起",
            .choosePieces: "內容", .noResults: "沒有相符項目", .fullPanel: "完整面板",
            .emptyMix: "編輯主頁並選擇此小工具的內容", .moveEarlier: "往前移", .moveLater: "往後移",
        ],
        .zhHK: [
            .search: "搜尋所有控制項", .levels: "調整", .readings: "資訊", .actions: "動作",
            .windows: "視窗", .media: "媒體", .pages: "頁面", .features: "功能", .settings: "設定",
            .addToHome: "加入主頁", .addedToHome: "已加入主頁", .confirmAgain: "再按一次以確認",
            .mix: "組合", .mixHint: "任何控制項、開關和資訊，放在一起",
            .choosePieces: "內容", .noResults: "沒有相符項目", .fullPanel: "完整面板",
            .emptyMix: "編輯主頁並選擇此小工具的內容", .moveEarlier: "向前移", .moveLater: "向後移",
        ],
    ]
}

extension FeatureStrings {
    static func notchPieces(_ language: AppLanguage) -> NotchPiecesStrings {
        NotchPiecesStrings(NotchPiecesStrings.tables[language] ?? [:], fallback: NotchPiecesStrings.tables[.enUS] ?? [:])
    }
}
