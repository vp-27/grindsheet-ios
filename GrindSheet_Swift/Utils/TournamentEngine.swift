import Foundation

class TournamentEngine {
    
    // MARK: - Constants
    
    static let prAchievementPoints = 50
    static let exerciseCompletedPoints = 8
    static let dailyWorkoutBasePoints = 6
    static let exerciseVarietyBonusPoints = 4
    static let improvementPercentMultiplier = 2
    static let consistencyBonusPoints = 60
    static let weekendBonusPoints = 8
    static let categoryCompletionPoints = 50
    static let coreFocusBonusPoints = 15
    static let takeoverBonusPoints = 20
    static let closeWinBonusPoints = 10
    static let firstTimePrPoints = 10
    static let newExerciseBonusPoints = 25
    static let improvementCap = 50
    static let maxNewExercisesPerCategory = 5
    
    static let harshRoasts = [
        "Your gym card is just a keychain accessory at this point.",
        "You log more rest days than workouts.",
        "If laziness was a sport, you'd be world champ.",
        "Your muscles are in witness protection.",
        "Even your shadow skips leg day.",
        "You're the reason the dumbbells collect dust.",
        "Your PR? Personal Retreat.",
        "The only thing you're lifting is expectations—then dropping them.",
        "You've got more excuses than reps.",
        "Your gains are missing—have you checked the lost and found?",
        "You rest so much, your Fitbit thinks you're dead.",
        "The treadmill misses you. It told me.",
        "You're the before photo in every ad.",
        "Your sweat glands filed for unemployment.",
        "You're one workout away from a comeback. And you keep missing it.",
        "If you worked out as much as you talk about it, you'd be in first place.",
        "Your gym shoes are in mint condition.",
        "Even the yoga mats are judging you.",
        "You're the before image in before and after.",
        "Your biceps are on a milk carton—missing since January."
    ]
    
    static let secondPlaceRoasts = [
        "First place but make it fancy 🥈",
        "You're the sequel nobody asked for.",
        "You're the plot twist where the hero almost wins.",
        "Second place: the shadow of greatness.",
        "You're the warm-up act for the real champion.",
        "Almost there, but almost doesn't count in fitness.",
        "Second place: where effort meets reality.",
        "You're the runner-up in a one-person race.",
        "Second place: the silver lining of losing.",
        "You're the backup plan for victory.",
        "Second place: the art of being nearly unstoppable.",
        "You're the reason first place looks so good.",
        "Second place: the ultimate motivator for next time.",
        "You're the benchmark for everyone else's success.",
        "Second place: the proof that you're almost elite.",
        "You're the NPC in someone else's fitness journey.",
        "Second place: the influencer of mediocrity.",
        "You're the Spotify ad between first place's PRs.",
        "Second place: the plot twist no one saw coming, but no one cared about either.",
        "You're the TikTok trend that peaked too soon.",
        "{name} is writing your fitness obituary.",
        "Second place: {name} is using your effort as a warm-up.",
        "You're the reason {name} sleeps easy at night.",
        "{name} called—they said thanks for the easy win.",
        "Second place: {name} is the main character, and you're the side quest."
    ]
    
    static let thirdPlaceRoasts = [
        "Bronze is just warm-up 🥉",
        "Podium's getting cold 🧊",
        "Third place: the consolation prize of effort.",
        "You're the reason second place feels better about themselves.",
        "{name} and second place are sharing a laugh at your expense.",
        "Third place: the participation trophy of podiums.",
        "You're the buffer between greatness and mediocrity.",
        "{name} is using your effort as a cooldown.",
        "Third place: the sidekick of the sidekick.",
        "You're the reason the podium has three steps.",
        "{name} called—they said thanks for keeping the podium warm."
    ]
    
    // MARK: - Date Helpers
    
    static func getCurrentWeekDates(for date: Date = Date()) -> (start: Date, end: Date) {
        var calendar = Calendar.current
        calendar.firstWeekday = 2 // Set first weekday to Monday (2)
        
        let startOfDay = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: startOfDay)
        
        let daysToSubtract = weekday == 1 ? -6 : (2 - weekday)
        
        guard let monday = calendar.date(byAdding: .day, value: daysToSubtract, to: startOfDay) else {
            return (startOfDay, startOfDay)
        }
        
        let start = calendar.startOfDay(for: monday)
        
        guard let sunday = calendar.date(byAdding: .day, value: 6, to: start),
              let end = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: sunday) else {
            return (start, start)
        }
        
        return (start, end)
    }
    
    static func generateTournamentId(weekStart: Date) -> String {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: weekStart)
        let week = calendar.component(.weekOfYear, from: weekStart)
        return "tournament-\(year)-w\(week)"
    }
    
    static func isWeekend(_ date: Date) -> Bool {
        let day = Calendar.current.component(.weekday, from: date)
        return day == 1 || day == 7 // 1 = Sunday, 7 = Saturday
    }
    
    // MARK: - Points & Badge Calculation
    
    static func calculateTournamentPoints(
        user: UserProfile,
        logs: [ExerciseLog],
        exercises: [Exercise],
        categories: [Category],
        tournamentStart: Date,
        tournamentEnd: Date,
        allLogs: [ExerciseLog] = [],
        allUsers: [UserProfile] = []
    ) -> TournamentParticipant {
        
        let calendar = Calendar.current
        
        // Filter logs for this user and current tournament window
        let userLogs = logs.filter { log in
            log.userId == user.id &&
            log.timestamp >= tournamentStart &&
            log.timestamp <= tournamentEnd
        }
        
        // Initial point breakdown
        var breakdown = PointsBreakdown(
            prPoints: 0,
            consistencyPoints: 0,
            improvementPoints: 0,
            participationPoints: 0,
            bonusPoints: 0,
            competitivePoints: 0,
            exercisePoints: 0,
            varietyPoints: 0
        )
        
        // Track workout days in YYYY-MM-DD
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        
        let workoutDatesSet = Set(userLogs.map { dateFormatter.string(from: $0.timestamp) })
        let workoutDays = Array(workoutDatesSet).sorted()
        
        // Count weekend workout days
        let weekendWorkoutDays = workoutDays.filter { dateStr in
            if let date = dateFormatter.date(from: dateStr) {
                return isWeekend(date)
            }
            return false
        }.count
        
        // Exercise counting and mapping per day
        var exercisesPerDay: [String: Int] = [:]
        var uniqueExercises = Set<UUID>()
        var coreExercises = 0
        
        userLogs.forEach { log in
            uniqueExercises.insert(log.exerciseId)
            
            let dateKey = dateFormatter.string(from: log.timestamp)
            exercisesPerDay[dateKey] = (exercisesPerDay[dateKey] ?? 0) + 1
            
            // Check for core exercises (abs, core, plank, etc.)
            if let exercise = exercises.first(where: { $0.id == log.exerciseId }) {
                let name = exercise.name.lowercased()
                if name.contains("core") || name.contains("abs") || name.contains("plank") ||
                    name.contains("crunch") || name.contains("russian twist") || name.contains("mountain climber") {
                    coreExercises += 1
                    breakdown.bonusPoints += coreFocusBonusPoints
                }
            }
        }
        
        // Exercise completed points (8 pts per log)
        breakdown.exercisePoints = userLogs.count * exerciseCompletedPoints
        
        // Daily base workouts and variety points
        var varietyDays: [VarietyDay] = []
        exercisesPerDay.forEach { date, count in
            if count >= 2 {
                breakdown.participationPoints += dailyWorkoutBasePoints
                if count > 2 {
                    let varietyBonus = (count - 2) * exerciseVarietyBonusPoints
                    breakdown.varietyPoints += varietyBonus
                    varietyDays.append(VarietyDay(date: date, exerciseCount: count, bonus: varietyBonus))
                }
            }
        }
        
        // Weekend bonus (8 pts per weekend log)
        var weekendWorkoutsCount = 0
        userLogs.forEach { log in
            if isWeekend(log.timestamp) {
                breakdown.bonusPoints += weekendBonusPoints
                weekendWorkoutsCount += 1
            }
        }
        
        // Consistency bonus (5+ days in a week = 60 pts)
        if workoutDatesSet.count >= 5 {
            breakdown.consistencyPoints += consistencyBonusPoints
        }
        
        // PR & Improvement calculations
        var prDetails: [PRDetail] = []
        var improvementDetails: [PRDetail] = []
        var competitiveDetails: [CompetitiveDetail] = []
        var exerciseProgress: [UUID: (hadPR: Bool, improvementPercent: Double)] = [:]
        
        exercises.forEach { exercise in
            let exerciseLogs = allLogs.filter { $0.exerciseId == exercise.id }
            let userExerciseLogs = exerciseLogs.filter { $0.userId == user.id }
            if userExerciseLogs.isEmpty { return }
            
            let tournamentLogs = userExerciseLogs.filter {
                $0.timestamp >= tournamentStart && $0.timestamp <= tournamentEnd
            }
            
            if !tournamentLogs.isEmpty {
                let maxTournamentWeight = tournamentLogs.map { $0.weight }.max() ?? 0
                let preTournamentLogs = userExerciseLogs.filter { $0.timestamp < tournamentStart }
                
                var achievedPR = false
                var improvementPercent = 0.0
                var previousBest = 0.0
                
                if !preTournamentLogs.isEmpty {
                    previousBest = preTournamentLogs.map { $0.weight }.max() ?? 0
                    let firstLogWeight = userExerciseLogs.map { $0.weight }.min() ?? previousBest
                    
                    if maxTournamentWeight > previousBest {
                        improvementPercent = ((maxTournamentWeight - previousBest) / previousBest) * 100
                        
                        // Improvement points (2 pts per 1%, capped at 50 pts per exercise)
                        let rawImprovementPoints = Int(improvementPercent) * 2
                        let improvementPoints = min(rawImprovementPoints, improvementCap)
                        breakdown.improvementPoints += improvementPoints
                        
                        // Evaluate if meaningful PR
                        if isMeaningfulPR(previousBest: previousBest, newBest: maxTournamentWeight, firstLogWeight: firstLogWeight) {
                            achievedPR = true
                            breakdown.prPoints += prAchievementPoints
                            exerciseProgress[exercise.id] = (hadPR: true, improvementPercent: improvementPercent)
                            
                            let prLog = tournamentLogs.first { $0.weight == maxTournamentWeight }
                            prDetails.append(PRDetail(
                                exerciseId: exercise.id,
                                exerciseName: exercise.name,
                                weight: maxTournamentWeight,
                                previousBest: previousBest,
                                achievedAt: prLog?.timestamp ?? tournamentLogs[0].timestamp,
                                improvementPercent: improvementPercent
                            ))
                        } else {
                            exerciseProgress[exercise.id] = (hadPR: false, improvementPercent: improvementPercent)
                            
                            let impLog = tournamentLogs.first { $0.weight == maxTournamentWeight }
                            improvementDetails.append(PRDetail(
                                exerciseId: exercise.id,
                                exerciseName: exercise.name,
                                weight: maxTournamentWeight,
                                previousBest: previousBest,
                                achievedAt: impLog?.timestamp ?? tournamentLogs[0].timestamp,
                                improvementPercent: improvementPercent
                            ))
                        }
                    }
                } else {
                    // First time logging this exercise (not a PR)
                    breakdown.bonusPoints += firstTimePrPoints
                }
                
                // Competitive bonus logic
                if achievedPR || (improvementPercent > 0 && maxTournamentWeight > previousBest) || preTournamentLogs.isEmpty {
                    allUsers.forEach { otherUser in
                        if otherUser.id == user.id { return }
                        
                        let otherLogs = allLogs.filter {
                            $0.userId == otherUser.id &&
                            $0.exerciseId == exercise.id &&
                            $0.timestamp <= tournamentEnd
                        }
                        if otherLogs.isEmpty { return }
                        
                        let otherBest = otherLogs.map { $0.weight }.max() ?? 0
                        if maxTournamentWeight > otherBest {
                            // Takeover bonus (20 pts)
                            breakdown.competitivePoints += takeoverBonusPoints
                            competitiveDetails.append(CompetitiveDetail(
                                exerciseId: exercise.id,
                                exerciseName: exercise.name,
                                type: "Takeover",
                                targetUser: otherUser.name,
                                points: takeoverBonusPoints
                            ))
                            
                            // Close win bonus (10 pts)
                            if (maxTournamentWeight - otherBest) / otherBest < 0.05 {
                                breakdown.competitivePoints += closeWinBonusPoints
                                competitiveDetails.append(CompetitiveDetail(
                                    exerciseId: exercise.id,
                                    exerciseName: exercise.name,
                                    type: "Close Win",
                                    targetUser: otherUser.name,
                                    points: closeWinBonusPoints
                                ))
                            }
                        }
                    }
                }
            }
        }
        
        // Category completion bonus (50 pts if all categories worked)
        let categoriesWorked = Set(
            userLogs.compactMap { log in
                exercises.first { $0.id == log.exerciseId }?.categoryId
            }
        )
        if categoriesWorked.count >= categories.count && !categories.isEmpty {
            breakdown.bonusPoints += categoryCompletionPoints
        }
        
        // New exercise bonus logic (25 pts per new exercise, category cap of 5)
        var newExerciseBonusTotalPoints = 0
        categories.forEach { category in
            let categoryExerciseIds = exercises.filter { $0.categoryId == category.id }.map { $0.id }
            
            // Exercises logged in this category BEFORE tournament
            let preUniqueExercises = Set(
                allLogs.filter { log in
                    log.userId == user.id &&
                    log.timestamp < tournamentStart &&
                    categoryExerciseIds.contains(log.exerciseId)
                }.map { $0.exerciseId }
            )
            
            // Unique exercises logged in this category DURING tournament
            let tourUniqueExercises = Set(
                userLogs.filter { categoryExerciseIds.contains($0.exerciseId) }.map { $0.exerciseId }
            )
            
            var newExercisesCount = 0
            tourUniqueExercises.forEach { exId in
                if !preUniqueExercises.contains(exId) && preUniqueExercises.count < maxNewExercisesPerCategory {
                    if preUniqueExercises.count + newExercisesCount < maxNewExercisesPerCategory {
                        newExercisesCount += 1
                    }
                }
            }
            newExerciseBonusTotalPoints += newExercisesCount * newExerciseBonusPoints
        }
        breakdown.bonusPoints += newExerciseBonusTotalPoints
        
        let stats = ExerciseStats(
            totalExercises: userLogs.count,
            uniqueExercises: uniqueExercises.count,
            averageExercisesPerDay: workoutDatesSet.isEmpty ? 0 : Double(userLogs.count) / Double(workoutDatesSet.count),
            coreExercises: coreExercises,
            varietyDays: varietyDays,
            newExerciseBonusPoints: newExerciseBonusTotalPoints
        )
        
        // Badges calculation
        let badges = calculateBadges(
            user: user,
            userLogs: userLogs,
            exerciseProgress: exerciseProgress,
            workoutDates: workoutDatesSet,
            categoriesWorked: categoriesWorked,
            allCategories: categories,
            allLogs: allLogs,
            tournamentStart: tournamentStart,
            stats: stats
        )
        
        // Append badge points to breakdown
        let badgePoints = badges.reduce(0) { $0 + $1.points }
        breakdown.bonusPoints += badgePoints
        
        // Generate Goal Progress Trackers
        let trackers = generateProgressTrackers(
            user: user,
            userLogs: userLogs,
            exercises: exercises,
            categories: categories,
            workoutDates: workoutDatesSet,
            weekendWorkoutDays: weekendWorkoutDays,
            stats: stats,
            prDetails: prDetails,
            competitiveDetails: competitiveDetails,
            exercisesPerDay: exercisesPerDay,
            categoriesWorked: categoriesWorked
        )
        
        // Grand total points
        let totalPoints = breakdown.prPoints +
                          breakdown.consistencyPoints +
                          breakdown.improvementPoints +
                          breakdown.participationPoints +
                          breakdown.bonusPoints +
                          breakdown.competitivePoints +
                          breakdown.exercisePoints +
                          breakdown.varietyPoints
        
        return TournamentParticipant(
            userId: user.id,
            user: user,
            totalPoints: totalPoints,
            pointsBreakdown: breakdown,
            rank: 0,
            badges: badges,
            workoutDays: workoutDays,
            prDetails: prDetails,
            improvementDetails: improvementDetails,
            competitiveDetails: competitiveDetails,
            exerciseStats: stats,
            progressTrackers: trackers
        )
    }
    
    private static func isMeaningfulPR(previousBest: Double, newBest: Double, firstLogWeight: Double) -> Bool {
        let absGain = newBest - previousBest
        let pctGain = previousBest > 0 ? ((newBest - previousBest) / previousBest) * 100 : 0
        
        if firstLogWeight < 25 {
            // Light weights: 20% improvement or +2.5 lbs
            return pctGain >= 20 || absGain >= 2.5
        } else {
            // Mid/Heavy weights: 10% improvement or +5 lbs
            return pctGain >= 10 || absGain >= 5
        }
    }
    
    private static func calculateBadges(
        user: UserProfile,
        userLogs: [ExerciseLog],
        exerciseProgress: [UUID: (hadPR: Bool, improvementPercent: Double)],
        workoutDates: Set<String>,
        categoriesWorked: Set<UUID>,
        allCategories: [Category],
        allLogs: [ExerciseLog],
        tournamentStart: Date,
        stats: ExerciseStats
    ) -> [TournamentBadge] {
        var badges: [TournamentBadge] = []
        let now = Date()
        
        // 1. First PR badge
        let hasPR = exerciseProgress.values.contains { $0.hadPR }
        if hasPR {
            badges.append(TournamentBadge(
                id: "\(user.id)-first-pr",
                type: .firstPr,
                name: BadgeType.firstPr.name,
                description: BadgeType.firstPr.description,
                points: BadgeType.firstPr.points,
                earnedAt: now
            ))
        }
        
        // 2. Consistency King (all 7 days)
        if workoutDates.count == 7 {
            badges.append(TournamentBadge(
                id: "\(user.id)-consistency-king",
                type: .consistencyKing,
                name: BadgeType.consistencyKing.name,
                description: BadgeType.consistencyKing.description,
                points: BadgeType.consistencyKing.points,
                earnedAt: now
            ))
        }
        
        // 3. Weekend Warrior (both weekend days)
        let weekendDaysLogged = workoutDates.filter { dateStr in
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            if let date = df.date(from: dateStr) {
                return isWeekend(date)
            }
            return false
        }
        if weekendDaysLogged.count >= 2 {
            badges.append(TournamentBadge(
                id: "\(user.id)-weekend-warrior",
                type: .weekendWarrior,
                name: BadgeType.weekendWarrior.name,
                description: BadgeType.weekendWarrior.description,
                points: BadgeType.weekendWarrior.points,
                earnedAt: now
            ))
        }
        
        // 4. Category Master (all categories worked)
        if categoriesWorked.count >= allCategories.count && !allCategories.isEmpty {
            badges.append(TournamentBadge(
                id: "\(user.id)-category-master",
                type: .categoryMaster,
                name: BadgeType.categoryMaster.name,
                description: BadgeType.categoryMaster.description,
                points: BadgeType.categoryMaster.points,
                earnedAt: now
            ))
        }
        
        // 5. Perfect Week (PR + all 7 days)
        if hasPR && workoutDates.count == 7 {
            badges.append(TournamentBadge(
                id: "\(user.id)-perfect-week",
                type: .perfectWeek,
                name: BadgeType.perfectWeek.name,
                description: BadgeType.perfectWeek.description,
                points: BadgeType.perfectWeek.points,
                earnedAt: now
            ))
        }
        
        // 6. Newcomer Bonus (first time participating)
        let preLogsCount = allLogs.filter { log in
            log.userId == user.id &&
            log.timestamp < tournamentStart
        }.count
        
        if preLogsCount == 0 && !userLogs.isEmpty {
            badges.append(TournamentBadge(
                id: "\(user.id)-newcomer-bonus",
                type: .newcomerBonus,
                name: BadgeType.newcomerBonus.name,
                description: BadgeType.newcomerBonus.description,
                points: BadgeType.newcomerBonus.points,
                earnedAt: now
            ))
        }
        
        // 7. Volume Crusher (3.5+ exercises per workout)
        if stats.averageExercisesPerDay >= 3.5 {
            badges.append(TournamentBadge(
                id: "\(user.id)-volume-crusher",
                type: .volumeCrusher,
                name: BadgeType.volumeCrusher.name,
                description: BadgeType.volumeCrusher.description,
                points: BadgeType.volumeCrusher.points,
                earnedAt: now
            ))
        }
        
        // 8. Core Destroyer (6+ core exercises logged)
        if stats.coreExercises >= 6 {
            badges.append(TournamentBadge(
                id: "\(user.id)-core-destroyer",
                type: .coreDestroyer,
                name: BadgeType.coreDestroyer.name,
                description: BadgeType.coreDestroyer.description,
                points: BadgeType.coreDestroyer.points,
                earnedAt: now
            ))
        }
        
        return badges
    }
    
    private static func generateProgressTrackers(
        user: UserProfile,
        userLogs: [ExerciseLog],
        exercises: [Exercise],
        categories: [Category],
        workoutDates: Set<String>,
        weekendWorkoutDays: Int,
        stats: ExerciseStats,
        prDetails: [PRDetail],
        competitiveDetails: [CompetitiveDetail],
        exercisesPerDay: [String: Int],
        categoriesWorked: Set<UUID>
    ) -> [String: ProgressTrackerData] {
        var trackers: [String: ProgressTrackerData] = [:]
        
        let today = Date()
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let todayStr = dateFormatter.string(from: today)
        
        // Daily goal: 2+ exercises today
        let loggedToday = exercisesPerDay[todayStr] ?? 0
        trackers["dailyWorkout"] = ProgressTrackerData(
            current: Double(loggedToday),
            goal: 2,
            text: "Log a workout today (2+ exercises)",
            points: dailyWorkoutBasePoints,
            isAchieved: loggedToday >= 2,
            completedAt: loggedToday >= 2 ? today : nil
        )
        
        // Consistency: 5 workout days
        let consistCount = workoutDates.count
        trackers["consistency"] = ProgressTrackerData(
            current: Double(consistCount),
            goal: 5,
            text: "5 Workout Days",
            points: consistencyBonusPoints,
            isAchieved: consistCount >= 5,
            completedAt: consistCount >= 5 ? today : nil
        )
        
        // Muscle groups: work all muscle groups
        let workedCount = categoriesWorked.count
        let goalCount = categories.count
        trackers["categoryCompletion"] = ProgressTrackerData(
            current: Double(workedCount),
            goal: Double(goalCount),
            text: "Work All Muscle Groups",
            points: categoryCompletionPoints,
            isAchieved: workedCount >= goalCount && goalCount > 0,
            completedAt: (workedCount >= goalCount && goalCount > 0) ? today : nil
        )
        
        // Weekend: workout both weekend days
        trackers["weekendWarrior"] = ProgressTrackerData(
            current: Double(weekendWorkoutDays),
            goal: 2,
            text: "Weekend Warrior",
            points: BadgeType.weekendWarrior.points,
            isAchieved: weekendWorkoutDays >= 2,
            completedAt: weekendWorkoutDays >= 2 ? today : nil
        )
        
        // Core focus: 6+ core exercises
        trackers["coreDestroyer"] = ProgressTrackerData(
            current: Double(stats.coreExercises),
            goal: 6,
            text: "6+ Core Exercises",
            points: BadgeType.coreDestroyer.points,
            isAchieved: stats.coreExercises >= 6,
            completedAt: stats.coreExercises >= 6 ? today : nil
        )
        
        // Avg exercise volume: 3.5+ exercises per day
        trackers["volumeCrusher"] = ProgressTrackerData(
            current: stats.averageExercisesPerDay,
            goal: 3.5,
            text: "Avg. 3.5+ Exercises/Day",
            points: BadgeType.volumeCrusher.points,
            isAchieved: stats.averageExercisesPerDay >= 3.5,
            completedAt: stats.averageExercisesPerDay >= 3.5 ? today : nil
        )
        
        // Set PR
        let prCount = prDetails.count
        trackers["setPR"] = ProgressTrackerData(
            current: Double(prCount),
            goal: 1,
            text: "Set a new Personal Record",
            points: prAchievementPoints,
            isAchieved: prCount >= 1,
            completedAt: prCount >= 1 ? prDetails[0].achievedAt : nil
        )
        
        // Beat Friend
        let beatCount = competitiveDetails.count
        trackers["beatFriend"] = ProgressTrackerData(
            current: Double(beatCount),
            goal: 1,
            text: "Beat a friend's record",
            points: takeoverBonusPoints,
            isAchieved: beatCount >= 1,
            completedAt: beatCount >= 1 ? today : nil
        )
        
        // Variety: 4+ in one day
        let maxVariety = exercisesPerDay.values.max() ?? 0
        trackers["exerciseVariety"] = ProgressTrackerData(
            current: Double(maxVariety),
            goal: 4,
            text: "Daily Exercise Variety (4+ in one day)",
            points: 20,
            isAchieved: maxVariety >= 4,
            completedAt: maxVariety >= 4 ? today : nil
        )
        
        // Total Volume: 15 exercises
        let totalCount = stats.totalExercises
        trackers["totalVolume"] = ProgressTrackerData(
            current: Double(totalCount),
            goal: 15,
            text: "Complete 15 total exercises",
            points: 40,
            isAchieved: totalCount >= 15,
            completedAt: totalCount >= 15 ? today : nil
        )
        
        return trackers
    }
    
    // MARK: - Tournament Generators
    
    static func generateCurrentTournament(
        users: [UserProfile],
        logs: [ExerciseLog],
        exercises: [Exercise],
        categories: [Category]
    ) -> Tournament {
        let dates = getCurrentWeekDates()
        let tournamentId = generateTournamentId(weekStart: dates.start)
        
        var participants = users.map { user in
            calculateTournamentPoints(
                user: user,
                logs: logs,
                exercises: exercises,
                categories: categories,
                tournamentStart: dates.start,
                tournamentEnd: dates.end,
                allLogs: logs,
                allUsers: users
            )
        }
        
        // Award the Improvement Star badge to the user(s) with the highest maximum improvement percentage
        // if they achieved greater than 0% improvement.
        var maxImprovement = 0.0
        participants.forEach { participant in
            let maxImp = participant.prDetails.map { $0.improvementPercent }.max() ?? 0
            if maxImp > maxImprovement {
                maxImprovement = maxImp
            }
        }
        
        if maxImprovement > 0 {
            for i in 0..<participants.count {
                let maxImp = participants[i].prDetails.map { $0.improvementPercent }.max() ?? 0
                if maxImp == maxImprovement {
                    var currentBadges = participants[i].badges
                    currentBadges.append(TournamentBadge(
                        id: "\(participants[i].userId)-improvement-star",
                        type: .improvementStar,
                        name: BadgeType.improvementStar.name,
                        description: BadgeType.improvementStar.description,
                        points: BadgeType.improvementStar.points,
                        earnedAt: Date()
                    ))
                    
                    let newPointsBreakdown = PointsBreakdown(
                        prPoints: participants[i].pointsBreakdown.prPoints,
                        consistencyPoints: participants[i].pointsBreakdown.consistencyPoints,
                        improvementPoints: participants[i].pointsBreakdown.improvementPoints,
                        participationPoints: participants[i].pointsBreakdown.participationPoints,
                        bonusPoints: participants[i].pointsBreakdown.bonusPoints + BadgeType.improvementStar.points,
                        competitivePoints: participants[i].pointsBreakdown.competitivePoints,
                        exercisePoints: participants[i].pointsBreakdown.exercisePoints,
                        varietyPoints: participants[i].pointsBreakdown.varietyPoints
                    )
                    
                    let newTotalPoints = participants[i].totalPoints + BadgeType.improvementStar.points
                    
                    participants[i] = TournamentParticipant(
                        userId: participants[i].userId,
                        user: participants[i].user,
                        totalPoints: newTotalPoints,
                        pointsBreakdown: newPointsBreakdown,
                        rank: 0,
                        badges: currentBadges,
                        workoutDays: participants[i].workoutDays,
                        prDetails: participants[i].prDetails,
                        improvementDetails: participants[i].improvementDetails,
                        competitiveDetails: participants[i].competitiveDetails,
                        exerciseStats: participants[i].exerciseStats,
                        progressTrackers: participants[i].progressTrackers
                    )
                }
            }
        }
        
        // Sort by total points descending and assign ranks
        participants.sort { $0.totalPoints > $1.totalPoints }
        for index in 0..<participants.count {
            participants[index].rank = index + 1
        }
        
        let now = Date()
        var status = "active"
        if now < dates.start {
            status = "upcoming"
        } else if now > dates.end {
            status = "completed"
        }
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        
        return Tournament(
            id: tournamentId,
            name: "Week of \(dateFormatter.string(from: dates.start))",
            weekStart: dates.start,
            weekEnd: dates.end,
            status: status,
            participants: participants,
            type: .weeklyGeneral,
            description: "Weekly tournament for all exercises and categories"
        )
    }
    
    static func generateTournamentHistory(
        users: [UserProfile],
        logs: [ExerciseLog],
        exercises: [Exercise],
        categories: [Category],
        weeksBack: Int = 4
    ) -> [Tournament] {
        var tournaments: [Tournament] = []
        
        let calendar = Calendar.current
        
        for i in 1...weeksBack {
            guard let weekStart = calendar.date(byAdding: .day, value: -(7 * i), to: Date()) else { continue }
            
            // Go to Monday
            let dates = getCurrentWeekDates(for: weekStart)
            
            // Filter logs for this specific week
            let weekLogs = logs.filter { log in
                log.timestamp >= dates.start && log.timestamp <= dates.end
            }
            
            // Only generate tournament if there were workouts logged that week
            if !weekLogs.isEmpty {
                var participants = users.map { user in
                    calculateTournamentPoints(
                        user: user,
                        logs: logs,
                        exercises: exercises,
                        categories: categories,
                        tournamentStart: dates.start,
                        tournamentEnd: dates.end,
                        allLogs: logs,
                        allUsers: users
                    )
                }.filter { $0.totalPoints > 0 }
                
                if !participants.isEmpty {
                    participants.sort { $0.totalPoints > $1.totalPoints }
                    for index in 0..<participants.count {
                        participants[index].rank = index + 1
                    }
                    
                    let dateFormatter = DateFormatter()
                    dateFormatter.dateStyle = .medium
                    
                    tournaments.append(Tournament(
                        id: generateTournamentId(weekStart: dates.start),
                        name: "Week of \(dateFormatter.string(from: dates.start))",
                        weekStart: dates.start,
                        weekEnd: dates.end,
                        status: "completed",
                        participants: participants,
                        type: .weeklyGeneral,
                        description: "Weekly tournament for all exercises and categories"
                    ))
                }
            }
        }
        
        return tournaments.reversed() // Most recent first
    }
    
    // MARK: - Countdown Helpers
    
    struct CountdownInfo {
        let text: String
        let urgency: String // "low" | "medium" | "high" | "critical" | "ended"
        let timeLeft: TimeInterval
    }
    
    static func getTournamentCountdown(endDate: Date) -> CountdownInfo {
        let now = Date()
        let diff = endDate.timeIntervalSince(now)
        
        if diff <= 0 {
            return CountdownInfo(text: "Ended", urgency: "ended", timeLeft: 0)
        }
        
        let calendar = Calendar.current
        let nowDay = calendar.component(.weekday, from: now) // 1 = Sunday, 2 = Monday, ..., 7 = Saturday
        
        let diffMinutes = Int(diff) / 60
        let diffHours = Int(diff) / 3600
        let diffDays = Int(diff) / 86400
        
        var text = ""
        if diffDays > 1 {
            text = "\(diffDays) days"
        } else if diffDays == 1 {
            text = "1 day"
        } else if diffHours > 1 {
            text = "\(diffHours) hours"
        } else if diffHours == 1 {
            text = "Final hour!"
        } else {
            text = "\(diffMinutes) minutes"
        }
        
        var urgency = "low"
        if now > endDate {
            urgency = "ended"
        } else if nowDay == 2 { // Monday
            urgency = "low"
        } else if nowDay == 3 || nowDay == 4 { // Tuesday, Wednesday
            urgency = "medium"
        } else if nowDay == 5 || nowDay == 6 { // Thursday, Friday
            urgency = "high"
        } else if nowDay == 7 || nowDay == 1 { // Saturday, Sunday
            urgency = "critical"
        }
        
        return CountdownInfo(text: text, urgency: urgency, timeLeft: diff)
    }
    
    // MARK: - Roasts Generator
    
    static func getCurrentUserRoast(tournament: Tournament, currentUserId: UUID) -> String {
        guard let currentParticipant = tournament.participants.first(where: { $0.userId == currentUserId }) else {
            return "Join the competition! Log a workout to get points."
        }
        
        if currentParticipant.totalPoints == 0 {
            let index = abs(currentParticipant.userId.hashValue) % harshRoasts.count
            return harshRoasts[index]
        }
        
        let participantsSorted = tournament.participants.sorted { $0.totalPoints > $1.totalPoints }
        guard let rankIndex = participantsSorted.firstIndex(where: { $0.userId == currentUserId }) else {
            return "Gravity seems stronger for you."
        }
        
        let rank = rankIndex + 1
        let topPerformer = participantsSorted.first
        
        if rank == 1 {
            let closeCompetitors = participantsSorted.filter { $0.totalPoints > 0 && ($0.totalPoints != currentParticipant.totalPoints) && (currentParticipant.totalPoints - $0.totalPoints <= 20) }
            if !closeCompetitors.isEmpty {
                return "Crown's getting heavy 👑"
            }
            return "Untouchable right now!"
        }
        
        if rank == 2 {
            let roast = secondPlaceRoasts[abs(currentParticipant.userId.hashValue) % secondPlaceRoasts.count]
            if roast.contains("{name}") {
                let topName = topPerformer?.user.name ?? "first place"
                return roast.replacingOccurrences(of: "{name}", with: topName)
            }
            return roast
        }
        
        if rank == 3 {
            let roast = thirdPlaceRoasts[abs(currentParticipant.userId.hashValue) % thirdPlaceRoasts.count]
            if roast.contains("{name}") {
                let topName = topPerformer?.user.name ?? "first place"
                return roast.replacingOccurrences(of: "{name}", with: topName)
            }
            return roast
        }
        
        if rank == tournament.participants.count && tournament.participants.count > 1 {
            return "Rock bottom has great WiFi."
        }
        
        if rank <= tournament.participants.count / 2 {
            return "Mediocrity loves company."
        }
        
        return "Gravity seems stronger for you."
    }
}
