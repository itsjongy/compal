//
//  Supabase.swift
//  Compal
//
//  Shared Supabase client. Requires the supabase-swift package
//  (https://github.com/supabase/supabase-swift) added to the Compal target.
//

import Foundation
import Supabase

enum SupabaseConfig {
    static let url = URL(string: "https://ukepwxykdmblfmqbnrzq.supabase.co")!

    // Publishable (anon) key from Project Settings → API Keys.
    // This key is safe to ship in the app because Row Level Security protects the data.
    // Never put the secret / service_role key here.
    static let publishableKey = "PASTE_YOUR_PUBLISHABLE_KEY_HERE"
}

let supabase = SupabaseClient(
    supabaseURL: SupabaseConfig.url,
    supabaseKey: SupabaseConfig.publishableKey
)
