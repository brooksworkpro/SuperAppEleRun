import Foundation

// Public primary/research sources for the statements shown in the app.
enum ResearchSources {
    static let rockport = URL(string: "https://pubmed.ncbi.nlm.nih.gov/3600239/")!
    static let byuJog = URL(string: "https://pubmed.ncbi.nlm.nih.gov/8455458/")!
    static let cooper = URL(string: "https://doi.org/10.1001/jama.1968.03140030033008")!
    static let cooperGuide = URL(string: "https://www.cooperinstitute.org/blog/50-years-of-the-cooper-12-minute-run")!
    static let fieldTestGuide = URL(string: "https://uhlibraries.pressbooks.pub/kin4370labmanualvirtual/chapter/chapter-8-methods-for-estimating-cardiorespiratory-fitness/")!
    static let who = URL(string: "https://www.who.int/publications/i/item/9789240015128")!
    static let aha = URL(string: "https://www.heart.org/en/healthy-living/exercise-and-physical-activity/fitness-basics/aha-recs-for-physical-activity-in-adults")!
    static let acsmExercise = URL(string: "https://pubmed.ncbi.nlm.nih.gov/21694556/")!
    /// NTNU 4×4: 4-minute hard efforts with 3-minute recoveries raised VO2max more than steady
    /// running at the same total work (Helgerud et al., Med Sci Sports Exerc 2007;39:665–671).
    static let helgerudIntervals = URL(string: "https://pubmed.ncbi.nlm.nih.gov/17414804/")!
    /// Estimated maximum heart rate 211 − 0.64 × age from 3,320 healthy adults, standard error
    /// 10.8 bpm (Nes et al., HUNT Fitness Study, Scand J Med Sci Sports 2013;23:697–704).
    static let nesMaxHeartRate = URL(string: "https://pubmed.ncbi.nlm.nih.gov/22376273/")!
    static let ahaStarting = URL(string: "https://www.heart.org/en/healthy-living/exercise-and-physical-activity/getting-active/getting-started---tips-for-long-term-exercise-success")!
    static let nhsStarting = URL(string: "https://www.nhs.uk/better-health/get-active/get-running-with-couch-to-5k/couch-to-5k-running-plan/")!
    static let progressionReview = URL(string: "https://pmc.ncbi.nlm.nih.gov/articles/PMC9528699/")!
    /// Frandsen et al., Br J Sports Med 2025;59(17):1203–1210. Observational cohort of 5,205
    /// runners: single sessions more than 10% longer than the longest in 30 days were linked
    /// to more overuse injuries; week-to-week changes weren't.
    static let sessionSpikes = URL(string: "https://pmc.ncbi.nlm.nih.gov/articles/PMC12421110/")!
    /// Buist et al., Am J Sports Med 2008;36(1):33–39 (GRONORUN). Randomized trial, 532 novice
    /// runners: a graded program using a weekly 10% rule didn't reduce injuries (20.8% vs 20.3%).
    static let weeklyRuleTrial = URL(string: "https://pubmed.ncbi.nlm.nih.gov/17940147/")!
    static let terrainEffort = URL(string: "https://itra.run/About/DiscoverTrailRunning")!
    static let huntEstimate = URL(string: "https://pubmed.ncbi.nlm.nih.gov/21502897/")!
    static let huntReference = URL(string: "https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0064319")!
    static let estimateAccuracy = URL(string: "https://pmc.ncbi.nlm.nih.gov/articles/PMC7428991/")!
    static let activityScoring = URL(string: "https://journals.lww.com/acsm-msse/fulltext/2020/07000/nonexercise_equations_for_determining_change_in.11.aspx")!
}
