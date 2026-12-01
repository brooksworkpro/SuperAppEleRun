import Foundation

// Specific transition instructions stay concise enough for the shortest jog interval.
// Longer encouragement rotates across workouts rather than resetting on every start.
enum CoachPhrases {
    static func transition(_ phase: WorkoutPhase) -> [String] {
        switch phase.title {
        case "Easy jog": return [
            "It's time to jog. Start relaxed, find your rhythm, and leave enough breath for a conversation. This interval is yours.",
            "Here comes your jog. Light steps, loose shoulders. You're building consistency, not chasing somebody else's speed.",
            "Let's jog. Give this interval a steady, comfortable effort. You can make it gentler whenever you need to.",
            "Your next jog starts now. Look ahead, settle your breathing, and take it one manageable step at a time.",
            "Time for an easy jog. You've already done the hard part of showing up. Find a pace you could talk through.",
            "Ease into your jog. Keep your hands relaxed and your steps natural. You've got a whole interval to find your rhythm.",
            "Jog time. No sprint needed. A controlled start gives you room to finish this interval feeling steady.",
            "Let's move into an easy jog. Let the effort fit today, not your last workout. This is your own progress."
        ]
        case "Walk": return [
            "And walk. That jog is done. Let your breathing settle and give yourself credit for following through.",
            "Walking recovery starts now. Keep it comfortable. Recovering well is part of doing the workout well.",
            "Bring it down to a walk. Shake out your hands, relax your shoulders, and reset for the next part.",
            "Time to walk. You don't have to prove anything in this recovery. Let the next few steps feel easier.",
            "Walk it out. Another interval in your story. Use this time to settle, not to chase a pace.",
            "Back to walking. Notice what you've already completed. Take this recovery at the pace you need."
        ]
        case "Warm up": return [
            "Let's start with a warm-up walk. You made time for yourself today. Build into a comfortable rhythm before the jogging begins.",
            "Your warm-up starts now. Easy walking first. Forget the rest of the day for a moment and focus on your next comfortable step.",
            "Welcome to your workout. Start walking gently. Today doesn't need to be perfect to be worth showing up for.",
            "Start your warm-up walk. Look ahead, loosen your hands, and give yourself time to arrive in this workout."
        ]
        case "Cool down": return [
            "It's cool-down time. Ease into a gentle walk. You followed through today; now give yourself room to finish gradually.",
            "Your cool-down starts now. Slow your walking comfortably. Take a moment to recognize the time you made for yourself.",
            "Let's cool down with walking. The intervals are behind you. Let your effort settle and carry this accomplishment into your day.",
            "Ease into your cool-down walk. No final push needed. A comfortable finish is a strong way to close this session."
        ]
        default: return [phase.cue]
        }
    }

    static let encouragement = openings.flatMap { start in reminders.map { start + " " + $0 } }
    private static let openings = [
        "You chose to show up, and you're still here. That is something to be proud of.",
        "You don't need a spectacular workout to build a habit. This ordinary, steady effort matters.",
        "This is time you set aside for yourself. Let it be yours, without comparing it to anyone else's.",
        "Think of this as practicing how to keep a promise to yourself, one manageable interval at a time.",
        "You've already put steps behind you. Focus on the part you're in now, not the whole distance ahead.",
        "There is no leaderboard you need to climb today. Your own comfortable rhythm is the one worth finding.",
        "Some days feel smoother than others. You can adapt today's effort and still be proud of the choice to move.",
        "Every recovery is a chance to reset. You don't need to carry the last interval into the next one.",
        "You're collecting experience, not proving a point. Notice what pace lets you feel steady and in control.",
        "Give yourself credit before the finish line. You made this space in your day, and that deserves recognition.",
        "A workout is not a debt to repay. It's a choice you get to shape around how you feel today.",
        "Picture finishing with something left in the tank. A manageable effort can be a confident effort."
    ]
    private static let reminders = [
        "Keep enough breath to talk. Slowing down is a smart adjustment, not a step backward.",
        "Let your shoulders drop and your hands soften. Find an easy rhythm without forcing your stride.",
        "Bring your attention to the path ahead. Choose safe footing and let the screen wait.",
        "If a hill changes the effort, shorten your steps or walk. You don't have to defend a number on a screen.",
        "Use the walking intervals fully. Recover at your own pace so the next decision stays yours.",
        "You can finish early or take a break. Consistency includes listening and adjusting, not pushing through every plan.",
        "Find a pace that fits the energy you have today. Your last workout doesn't set a demand for this one.",
        "Keep your arms swinging naturally. Small, comfortable adjustments can help you feel less tense.",
        "Look for the next safe stretch of path. One comfortable interval is enough to focus on right now.",
        "Don't turn the final minutes into a test. Stay controlled and leave room for your cool-down.",
        "Your recovery days belong in this routine too. Today's effort doesn't need to make up for anything.",
        "If you need water or a pause, take it. There is no rush to get back to a timer."
    ]
}
