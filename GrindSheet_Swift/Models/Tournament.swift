import Foundation

enum TournamentType: String, Codable, CaseIterable {
    case weeklyGeneral = "Weekly General"
    case categoryFocus = "Category Focus"
    case beginnerFriendly = "Beginner Friendly"
    case teamBattle = "Team Battle"
}

enum BadgeType: String, Codable, CaseIterable {
    case firstPr = "first_pr"
    case consistencyKing = "consistency_king"
    case improvementStar = "improvement_star"
    case weekendWarrior = "weekend_warrior"
    case categoryMaster = "category_master"
    case newcomerBonus = "newcomer_bonus"
    case perfectWeek = "perfect_week"
    case volumeCrusher = "volume_crusher"
    case coreDestroyer = "core_destroyer"
    
    var name: String {
        switch self {
        case .firstPr: return "First PR"
        case .consistencyKing: return "Consistency King"
        case .improvementStar: return "Improvement Star"
        case .weekendWarrior: return "Weekend Warrior"
        case .categoryMaster: return "Category Master"
        case .newcomerBonus: return "Newcomer Bonus"
        case .perfectWeek: return "Perfect Week"
        case .volumeCrusher: return "Volume Crusher"
        case .coreDestroyer: return "Core Destroyer"
        }
    }
    
    var description: String {
        switch self {
        case .firstPr: return "First personal record of the tournament"
        case .consistencyKing: return "Worked out every day this week"
        case .improvementStar: return "Highest improvement percentage"
        case .weekendWarrior: return "Worked out both weekend days"
        case .categoryMaster: return "Worked every muscle group"
        case .newcomerBonus: return "First tournament participation"
        case .perfectWeek: return "Achieved PRs and perfect consistency"
        case .volumeCrusher: return "Averaged 3.5+ exercises per workout"
        case .coreDestroyer: return "Completed 6+ core exercises this week"
        }
    }
    
    var points: Int {
        switch self {
        case .firstPr: return 25
        case .consistencyKing: return 50
        case .improvementStar: return 35
        case .weekendWarrior: return 20
        case .categoryMaster: return 30
        case .newcomerBonus: return 40
        case .perfectWeek: return 100
        case .volumeCrusher: return 35
        case .coreDestroyer: return 30
        }
    }
    
    var icon: String {
        switch self {
        case .firstPr: return "trophy.fill"
        case .consistencyKing: return "flame.fill"
        case .improvementStar: return "star.fill"
        case .weekendWarrior: return "calendar.badge.clock"
        case .categoryMaster: return "sparkles"
        case .newcomerBonus: return "hand.wave.fill"
        case .perfectWeek: return "crown.fill"
        case .volumeCrusher: return "scalemass.fill"
        case .coreDestroyer: return "bolt.shield.fill"
        }
    }
}

struct TournamentBadge: Identifiable, Codable, Hashable {
    let id: String
    let type: BadgeType
    let name: String
    let description: String
    let points: Int
    let earnedAt: Date
}

struct PointsBreakdown: Codable, Hashable {
    var prPoints: Int
    var consistencyPoints: Int
    var improvementPoints: Int
    var participationPoints: Int
    var bonusPoints: Int
    var competitivePoints: Int
    var exercisePoints: Int
    var varietyPoints: Int
}

struct PRDetail: Codable, Hashable {
    let exerciseId: UUID
    let exerciseName: String
    let weight: Double
    let previousBest: Double
    let achievedAt: Date
    let improvementPercent: Double
}

struct CompetitiveDetail: Codable, Hashable {
    let exerciseId: UUID
    let exerciseName: String
    let type: String // "Takeover" or "Close Win"
    let targetUser: String?
    let points: Int
}

struct ProgressTrackerData: Codable, Hashable {
    let current: Double
    let goal: Double
    let text: String
    let points: Int
    let isAchieved: Bool
    let completedAt: Date?
}

struct TournamentParticipant: Identifiable, Codable, Hashable {
    let userId: UUID
    let user: UserProfile
    let totalPoints: Int
    let pointsBreakdown: PointsBreakdown
    var rank: Int
    let badges: [TournamentBadge]
    let workoutDays: [String] // YYYY-MM-DD format
    let prDetails: [PRDetail]
    let improvementDetails: [PRDetail]
    let competitiveDetails: [CompetitiveDetail]
    let exerciseStats: ExerciseStats
    let progressTrackers: [String: ProgressTrackerData]
    
    var id: UUID { userId }
}

struct ExerciseStats: Codable, Hashable {
    let totalExercises: Int
    let uniqueExercises: Int
    let averageExercisesPerDay: Double
    let coreExercises: Int
    let varietyDays: [VarietyDay]
    let newExerciseBonusPoints: Int
}

struct VarietyDay: Codable, Hashable {
    let date: String // YYYY-MM-DD
    let exerciseCount: Int
    let bonus: Int
}

struct Tournament: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let weekStart: Date
    let weekEnd: Date
    let status: String // "upcoming" | "active" | "completed"
    let participants: [TournamentParticipant]
    let type: TournamentType
    let description: String?
}
