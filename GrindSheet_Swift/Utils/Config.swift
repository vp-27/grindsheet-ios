import Foundation

struct Config {
    // TODO(security): These values are hard-coded and committed to git. Left as-is for now.
    // Before this repo is shared or the app ships, move them out of source control:
    //   1. Put them in a gitignored `Secrets.xcconfig` and expose them through Info.plist
    //      (e.g. SUPABASE_URL / SUPABASE_ANON_KEY), reading them via `Bundle.main.infoDictionary`.
    //   2. Rotate the anon key in the Supabase dashboard (it remains in git history).
    //   3. Confirm Row Level Security is enabled on `exercise_logs`, `exercises` and `categories`.
    //      The anon key is designed to be public, so RLS is what actually protects the data.
    static let supabaseURL = "https://srjvkamauwiugyngkmie.supabase.co"
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNyanZrYW1hdXdpdWd5bmdrbWllIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDc0MDIyNTcsImV4cCI6MjA2Mjk3ODI1N30.ZJbGMccJ-xaaRCSEN_cO3pjn-MZF56z1YjXemx3SyT8"
}
