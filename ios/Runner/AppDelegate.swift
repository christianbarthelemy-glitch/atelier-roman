import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let voix = VoixSysteme()
  private var tache = UIBackgroundTaskIdentifier.invalid

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    exclureDonneesPriveesDeICloud()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messager = engineBridge.applicationRegistrar.messenger()

    // Lecture à voix haute. « lire » répond quand le texte a été entièrement prononcé (ou interrompu).
    FlutterMethodChannel(name: "graphiarium/voix", binaryMessenger: messager)
      .setMethodCallHandler { [voix] appel, resultat in
        switch appel.method {
        case "lire":
          let arguments = appel.arguments as? [String: Any]
          voix.lire(
            arguments?["texte"] as? String ?? "",
            vitesse: arguments?["vitesse"] as? Double ?? 1,
            fin: resultat)
        case "arreter":
          voix.arreter()
          resultat(nil)
        default:
          resultat(FlutterMethodNotImplemented)
        }
      }

    FlutterMethodChannel(name: "graphiarium/systeme", binaryMessenger: messager)
      .setMethodCallHandler { [weak self] appel, resultat in
        switch appel.method {
        case "polices":
          resultat(UIFont.familyNames)
        case "debutTache":
          self?.debutTache()
          resultat(nil)
        case "finTache":
          self?.finTache()
          resultat(nil)
        default:
          resultat(FlutterMethodNotImplemented)
        }
      }
  }

  /// Demande à iOS un délai pour finir d'enregistrer et de synchroniser en quittant l'application.
  private func debutTache() {
    finTache()
    tache = UIApplication.shared.beginBackgroundTask(withName: "synchronisation") { [weak self] in
      self?.finTache()
    }
  }

  private func finTache() {
    guard tache != .invalid else { return }
    UIApplication.shared.endBackgroundTask(tache)
    tache = .invalid
  }

  /// Réglages, mots de passe et modèles d'IA (plusieurs Go) restent hors des sauvegardes
  /// iCloud, comme sur Android. Les romans (Documents) y sont inclus.
  private func exclureDonneesPriveesDeICloud() {
    let fichiers = FileManager.default
    guard var dossier = fichiers.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
    try? fichiers.createDirectory(at: dossier, withIntermediateDirectories: true)
    var valeurs = URLResourceValues()
    valeurs.isExcludedFromBackup = true
    try? dossier.setResourceValues(valeurs)
  }
}

/// Voix de synthèse française d'iOS.
private final class VoixSysteme: NSObject, AVSpeechSynthesizerDelegate {
  private let synthese = AVSpeechSynthesizer()
  private var fin: FlutterResult?
  private var enCours: AVSpeechUtterance?

  override init() {
    super.init()
    synthese.delegate = self
  }

  func lire(_ texte: String, vitesse: Double, fin: @escaping FlutterResult) {
    arreter()
    // « playback » : la lecture s'entend même si l'iPad est en mode silencieux.
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .spokenAudio)
    try? session.setActive(true)

    let phrase = AVSpeechUtterance(string: texte)
    phrase.voice = Self.meilleureVoix
    let debit = AVSpeechUtteranceDefaultSpeechRate * Float(vitesse)
    phrase.rate = min(max(debit, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
    self.fin = fin
    enCours = phrase
    synthese.speak(phrase)
  }

  func arreter() {
    enCours = nil
    synthese.stopSpeaking(at: .immediate)
    repondre(false)
  }

  /// La voix française de meilleure qualité parmi celles installées.
  private static var meilleureVoix: AVSpeechSynthesisVoice? {
    AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language == "fr-FR" }
      .max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: "fr-FR")
  }

  private func repondre(_ ok: Bool) {
    let reponse = fin
    fin = nil
    reponse?(ok)
  }

  // La fin d'une phrase déjà remplacée par une autre est ignorée.
  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    DispatchQueue.main.async { if utterance === self.enCours { self.repondre(true) } }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    DispatchQueue.main.async { if utterance === self.enCours { self.repondre(false) } }
  }
}
