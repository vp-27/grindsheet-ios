import Foundation
import Supabase

class SupabaseService {
    static let shared = SupabaseService()
    
    let client: SupabaseClient
    
    private init() {
        guard let supabaseUrl = URL(string: Config.supabaseURL) else {
            fatalError("Invalid Supabase URL")
        }
        let supabaseKey = Config.supabaseAnonKey
        
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: supabaseKey)
    }
}
