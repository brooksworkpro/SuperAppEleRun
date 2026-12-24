import Foundation

/// One recorded observation, with a transcript in the selected coach's language.
enum CoachMoment: String, CaseIterable {
    case firstJog, mile, fiveK, record, consistency, unlock, summit, completion, ghost, ghostLead, fitness, returning

    var message: String {
        switch self {
        case .firstJog: "You finished your first full jog interval. Remember how that pace felt."
        case .mile: "Your first recorded mile is in the books. The whole distance counts, walks included."
        case .fiveK: "Five kilometers in one outing. That’s a first for your saved GPS workouts."
        case .record: "You held a longer jog interval than before. Compare today’s effort with your last one."
        case .consistency: "Three active days this week. Take a look at how they fit together in Progress."
        case .unlock: "You earned a new reward. You can see it in Awards."
        case .summit: "You reached a virtual summit. Open the flag to see the climb that got you there."
        case .ghost: "Your previous outing is your reference. Follow your own rhythm."
        case .ghostLead: "At your last matched GPS point, you were ahead of your previous time."
        case .fitness: "Your latest cardio age estimate is lower. Open your trend to see the change."
        case .returning: "Welcome back. Start with an easy walk and find your rhythm."
        case .completion: "Your workout is saved. Take a moment to look back at how it felt."
        }
    }

    func transcript(for coach: CoachVoice) -> String {
        switch coach {
        case .pedroSpanish, .oliviaSpanish: spanishMessage
        default: message
        }
    }

    private var spanishMessage: String {
        switch self {
        case .firstJog: "Completaste tu primer intervalo de trote. Recuerda cómo te sentiste a ese ritmo."
        case .mile: "Registraste tu primera milla. Cuenta todo el recorrido, incluso las caminatas."
        case .fiveK: "Cinco kilómetros en una sola salida. Es la primera vez en tus sesiones guardadas con GPS."
        case .record: "Mantuviste el trote durante más tiempo. Compara tu esfuerzo de hoy con el de la última vez."
        case .consistency: "Tres días de actividad esta semana. Revisa tu semana en Progreso."
        case .unlock: "Ganaste una nueva recompensa. Puedes verla en Premios."
        case .summit: "Llegaste a una cumbre virtual. Abre la bandera para ver el recorrido que te llevó hasta allí."
        case .ghost: "Tu salida anterior es una referencia. Sigue tu propio ritmo."
        case .ghostLead: "En el último punto de GPS que coincidió con tu ruta anterior, ibas por delante de tu tiempo anterior."
        case .fitness: "Tu última estimación de edad cardiovascular es más baja. Abre la gráfica para ver el cambio."
        case .returning: "Qué bueno tenerte de vuelta. Empieza caminando con calma y encuentra tu propio ritmo."
        case .completion: "Tu entrenamiento está guardado. Tómate un momento para recordar cómo te sentiste."
        }
    }

    static func finish(_ workout: WorkoutRecord, highlight: ClimbHighlight?, summit: Bool,
                       reward: Bool, history: [WorkoutRecord], calendar: Calendar = .current,
                       ghostLead: Int? = nil) -> Self {
        if summit { return .summit }
        if let moment = highlight?.moment { return moment }
        if let ghostLead, ghostLead > 0 { return .ghostLead }
        if reward { return .unlock }
        let start = MondayWeek.containing(workout.date, calendar: calendar).start
        let days = Set(history.filter {
            $0.id != workout.id && $0.date >= start && $0.date <= workout.date && (600...86_400).contains($0.seconds)
        }.map { calendar.startOfDay(for: $0.date) })
        if days.count == 2, (600...86_400).contains(workout.seconds),
           !days.contains(calendar.startOfDay(for: workout.date)) {
            return .consistency
        }
        return .completion
    }
}

extension RouteGhost {
    /// A matched point, never a claim that the whole route was faster. The
    /// final stop used to open review can happen after the last valid fix.
    func leadAtLastFix(_ record: WorkoutRecord) -> Int? {
        guard record.distanceWasEdited != true, var capture = record.capture,
              capture.gaps == 0, let end = capture.finishedAt, let measured = capture.recordedSeconds,
              abs(measured - record.seconds) < 1, let last = capture.points.last,
              let meters = last.cumulativeDistanceMeters, meters >= 60,
              abs(meters - capture.distanceMeters) <= 1, (0...8).contains(measured - last.elapsed),
              let km = record.completedDistanceKM, abs(km * 1000 - meters) <= 1 else { return nil }
        var through = end
        if let stop = capture.pauses.last, stop.end == nil {
            guard stop.start >= last.date, stop.start <= end else { return nil }
            through = stop.start
            capture.pauses.removeLast()
        }
        guard case .gap(let gap) = reading(capture, at: through), gap < 0 else { return nil }
        return -gap
    }
}
