import Foundation

/// UI strings (menus, alerts, options). Follows the system language: EN, FR, DE, ES, IT. Falls back to English.
/// The fake terminal content itself always stays in English, on purpose.
private let languages = ["en", "fr", "de", "es", "it"]

private let strings: [String: [String]] = [
    "about": ["About Termino", "À propos de Termino", "Über Termino", "Acerca de Termino", "Informazioni su Termino"],
    "checkUpdates": ["Check for Updates…", "Rechercher des mises à jour…", "Nach Updates suchen…", "Buscar actualizaciones…", "Verifica aggiornamenti…"],
    "checkAuto": ["Check Automatically", "Vérifier automatiquement", "Automatisch prüfen", "Buscar automáticamente", "Controlla automaticamente"],
    "hide": ["Hide Termino", "Masquer Termino", "Termino ausblenden", "Ocultar Termino", "Nascondi Termino"],
    "quit": ["Quit Termino", "Quitter Termino", "Termino beenden", "Salir de Termino", "Esci da Termino"],
    "view": ["View", "Affichage", "Darstellung", "Visualización", "Vista"],
    "oneTerm": ["1 Terminal", "1 terminal", "1 Terminal", "1 terminal", "1 terminale"],
    "nTerms": ["%d Terminals", "%d terminaux", "%d Terminals", "%d terminales", "%d terminali"],
    "shuffle": ["Shuffle Scenes", "Mélanger les scènes", "Szenen mischen", "Mezclar escenas", "Mescola scene"],
    "awake": ["Keep Mac Awake", "Empêcher la mise en veille", "Mac wach halten", "Mantener el Mac activo", "Mantieni il Mac attivo"],
    "fullscreen": ["Enter Full Screen", "Passer en plein écran", "Vollbildmodus", "Entrar en pantalla completa", "Attiva schermo intero"],
    "termColor": ["Terminal color", "Couleur du terminal", "Terminalfarbe", "Color del terminal", "Colore del terminale"],
    "upToDateT": ["You're up to date", "Vous êtes à jour", "Sie sind auf dem neuesten Stand", "Estás al día", "Sei aggiornato"],
    "upToDateM": ["Termino %@ is the latest version.", "Termino %@ est la dernière version.", "Termino %@ ist die neueste Version.", "Termino %@ es la última versión.", "Termino %@ è l'ultima versione."],
    "checkFailed": ["Couldn't check for updates", "Impossible de vérifier les mises à jour", "Updates konnten nicht gesucht werden", "No se pudo buscar actualizaciones", "Impossibile verificare gli aggiornamenti"],
    "available": ["Termino %@ is available", "Termino %@ est disponible", "Termino %@ ist verfügbar", "Termino %@ está disponible", "Termino %@ è disponibile"],
    "youHave": ["You have %@.", "Vous avez la version %@.", "Sie haben Version %@.", "Tienes la versión %@.", "Hai la versione %@."],
    "updateRestart": ["Update & Restart", "Mettre à jour et relancer", "Aktualisieren und neu starten", "Actualizar y reiniciar", "Aggiorna e riavvia"],
    "later": ["Later", "Plus tard", "Später", "Más tarde", "Più tardi"],
    "releasePage": ["Release Page", "Page de la version", "Release-Seite", "Página de la versión", "Pagina della release"],
    "updating": ["Termino — updating to %@…", "Termino — mise à jour vers %@…", "Termino — Update auf %@…", "Termino — actualizando a %@…", "Termino — aggiornamento a %@…"],
    "updateFailed": ["Update failed", "Échec de la mise à jour", "Update fehlgeschlagen", "Error al actualizar", "Aggiornamento non riuscito"],
    "errRead": ["Could not read the latest release from GitHub.", "Impossible de lire la dernière version sur GitHub.", "Die neueste Version konnte nicht von GitHub gelesen werden.", "No se pudo leer la última versión de GitHub.", "Impossibile leggere l'ultima release da GitHub."],
    "errAsset": ["Release %@ has no Termino-app.zip attached.", "La version %@ n'a pas de fichier Termino-app.zip.", "Release %@ enthält keine Termino-app.zip.", "La versión %@ no incluye Termino-app.zip.", "La release %@ non contiene Termino-app.zip."],
    "errArchive": ["The downloaded archive is invalid.", "L'archive téléchargée est invalide.", "Das heruntergeladene Archiv ist ungültig.", "El archivo descargado no es válido.", "L'archivio scaricato non è valido."],
    "errDownload": ["Download failed.", "Échec du téléchargement.", "Download fehlgeschlagen.", "Error en la descarga.", "Download non riuscito."],
    "errWrite": ["Termino can't write to %@. Update manually from the release page.", "Termino ne peut pas écrire dans %@. Mettez à jour manuellement depuis la page de la version.", "Termino kann nicht in %@ schreiben. Bitte manuell über die Release-Seite aktualisieren.", "Termino no puede escribir en %@. Actualiza manualmente desde la página de la versión.", "Termino non può scrivere in %@. Aggiorna manualmente dalla pagina della release."],
    "speed": ["Speed", "Vitesse", "Geschwindigkeit", "Velocidad", "Velocità"],
    "speedVerySlow": ["Very Slow", "Très lent", "Sehr langsam", "Muy lento", "Molto lento"],
    "speedSlow": ["Slow", "Lent", "Langsam", "Lento", "Lento"],
    "speedNormal": ["Normal", "Normal", "Normal", "Normal", "Normale"],
    "speedFast": ["Fast", "Rapide", "Schnell", "Rápido", "Veloce"],
    "repo": ["Source code on GitHub", "Code source sur GitHub", "Quellcode auf GitHub", "Código fuente en GitHub", "Codice sorgente su GitHub"],
    "openScenarios": ["Open Scenarios Folder", "Ouvrir le dossier des scénarios", "Szenarien-Ordner öffnen", "Abrir carpeta de escenarios", "Apri cartella scenari"],
    "saverCount": ["Number of terminals:", "Nombre de terminaux :", "Anzahl der Terminals:", "Número de terminales:", "Numero di terminali:"],
]

private let langIndex: Int = {
    for p in Locale.preferredLanguages {
        let code = String(p.prefix(2)).lowercased()
        if let i = languages.firstIndex(of: code) { return i }
    }
    return 0
}()

func L(_ key: String, _ args: CVarArg...) -> String {
    let row = strings[key]
    let f = row?[langIndex] ?? row?[0] ?? key
    return args.isEmpty ? f : String(format: f, arguments: args)
}
