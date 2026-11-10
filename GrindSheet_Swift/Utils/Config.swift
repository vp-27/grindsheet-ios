import Foundation

struct Config {
    // These are the Supabase project URL and client-side anon key, not an admin key.
    // Public client keys are designed to be included in iOS/web applications.
    // Access control must be enforced by Supabase Row Level Security (RLS).
    // Before releasing, verify policies for exercise_logs, exercises, and categories.
    // Never put a Supabase service_role key, private token, or signing secret here.
    static let supabaseURL = "https://srjvkamauwiugyngkmie.supabase.co"
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNyanZrYW1hdXdpdWd5bmdrbWllIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDc0MDIyNTcsImV4cCI6MjA2Mjk3ODI1N30.ZJbGMccJ-xaaRCSEN_cO3pjn-MZF56z1YjXemx3SyT8"
}
