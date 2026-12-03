//
//  Supabase.swift
//  Compal
//
//  Shared Supabase client, from the supabase-swift package
//  (https://github.com/supabase/supabase-swift).
//

import Foundation
import Supabase

enum SupabaseConfig {
    static let url = URL(string: "https://ukepwxykdmblfmqbnrzq.supabase.co")!

    /// Publishable (anon) key. Set SUPABASE_PUBLISHABLE_KEY in Config/Local.xcconfig;
    /// it reaches the app through Info.plist. It's safe to ship because Row Level
    /// Security protects the data. Never use the secret / service_role key.
    static let publishableKey: String = {
        let key = (Bundle.main.object(forInfoDictionaryKey: "SupabasePublishableKey") as? String) ?? ""
        if key.isEmpty || key.hasPrefix("$(") {
            print("⚠️ SUPABASE_PUBLISHABLE_KEY is not set. Add it to Config/Local.xcconfig.")
            return ""
        }
        return key
    }()

    static var isConfigured: Bool { !publishableKey.isEmpty }
}

let supabase = SupabaseClient(
    supabaseURL: SupabaseConfig.url,
    supabaseKey: SupabaseConfig.publishableKey,
    options: SupabaseClientOptions(
        // Opt in to the SDK's upcoming default: report the saved session right away.
        auth: .init(emitLocalSessionAsInitialSession: true)
    )
)
