export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.5"
  }
  public: {
    Tables: {
      agent_event_details: {
        Row: {
          cancelled_at: string | null
          event_id: string
          last_checked_at: string | null
          organizer_name: string | null
          source_url: string
          starts_on: string
        }
        Insert: {
          cancelled_at?: string | null
          event_id: string
          last_checked_at?: string | null
          organizer_name?: string | null
          source_url: string
          starts_on: string
        }
        Update: {
          cancelled_at?: string | null
          event_id?: string
          last_checked_at?: string | null
          organizer_name?: string | null
          source_url?: string
          starts_on?: string
        }
        Relationships: [
          {
            foreignKeyName: "agent_event_details_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: true
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
        ]
      }
      blocks: {
        Row: {
          blocked_id: string
          blocker_id: string
          created_at: string
        }
        Insert: {
          blocked_id: string
          blocker_id: string
          created_at?: string
        }
        Update: {
          blocked_id?: string
          blocker_id?: string
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "blocks_blocked_id_fkey"
            columns: ["blocked_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "blocks_blocker_id_fkey"
            columns: ["blocker_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      events: {
        Row: {
          background_url: string | null
          category: string | null
          category_other: string | null
          created_at: string | null
          created_by: string | null
          description: string | null
          dresscode: string | null
          ends_at: string | null
          event_date: string
          floors: string[] | null
          fuzzy_lat: number | null
          fuzzy_lng: number | null
          genres: string[] | null
          host_id: string
          id: string
          image_urls: string[] | null
          invite_code: string
          is_all_day: boolean
          is_public: boolean
          lat: number | null
          lng: number | null
          location: string
          max_guests: number | null
          min_age: number | null
          motto: string | null
          organizer_name: string | null
          price: number | null
          price_door: number | null
          price_early: number | null
          price_note: string | null
          schedule: Json | null
          ticket_url: string | null
          title: string
          website_url: string | null
          website_title: string | null
        }
        Insert: {
          background_url?: string | null
          category?: string | null
          category_other?: string | null
          created_at?: string | null
          created_by?: string | null
          description?: string | null
          dresscode?: string | null
          ends_at?: string | null
          event_date: string
          floors?: string[] | null
          fuzzy_lat?: number | null
          fuzzy_lng?: number | null
          genres?: string[] | null
          host_id: string
          id?: string
          image_urls?: string[] | null
          invite_code: string
          is_all_day?: boolean
          is_public?: boolean
          lat?: number | null
          lng?: number | null
          location: string
          max_guests?: number | null
          min_age?: number | null
          motto?: string | null
          organizer_name?: string | null
          price?: number | null
          price_door?: number | null
          price_early?: number | null
          price_note?: string | null
          schedule?: Json | null
          ticket_url?: string | null
          title: string
          website_url?: string | null
          website_title?: string | null
        }
        Update: {
          background_url?: string | null
          category?: string | null
          category_other?: string | null
          created_at?: string | null
          created_by?: string | null
          description?: string | null
          dresscode?: string | null
          ends_at?: string | null
          event_date?: string
          floors?: string[] | null
          fuzzy_lat?: number | null
          fuzzy_lng?: number | null
          genres?: string[] | null
          host_id?: string
          id?: string
          image_urls?: string[] | null
          invite_code?: string
          is_all_day?: boolean
          is_public?: boolean
          lat?: number | null
          lng?: number | null
          location?: string
          max_guests?: number | null
          min_age?: number | null
          motto?: string | null
          organizer_name?: string | null
          price?: number | null
          price_door?: number | null
          price_early?: number | null
          price_note?: string | null
          schedule?: Json | null
          ticket_url?: string | null
          title?: string
          website_url?: string | null
          website_title?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "events_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "events_host_id_fkey"
            columns: ["host_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      join_requests: {
        Row: {
          created_at: string
          event_id: string
          id: string
          user_id: string
        }
        Insert: {
          created_at?: string
          event_id: string
          id?: string
          user_id: string
        }
        Update: {
          created_at?: string
          event_id?: string
          id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "join_requests_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "join_requests_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      party_whatsapp: {
        Row: {
          event_id: string
          url: string
        }
        Insert: {
          event_id: string
          url: string
        }
        Update: {
          event_id?: string
          url?: string
        }
        Relationships: [
          {
            foreignKeyName: "party_whatsapp_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: true
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
        ]
      }
      pool_options: {
        Row: {
          created_at: string | null
          id: string
          label: string
          pool_id: string
          position: number
        }
        Insert: {
          created_at?: string | null
          id?: string
          label: string
          pool_id: string
          position?: number
        }
        Update: {
          created_at?: string | null
          id?: string
          label?: string
          pool_id?: string
          position?: number
        }
        Relationships: [
          {
            foreignKeyName: "pool_options_pool_id_fkey"
            columns: ["pool_id"]
            isOneToOne: false
            referencedRelation: "pools"
            referencedColumns: ["id"]
          },
        ]
      }
      pool_responses: {
        Row: {
          created_at: string | null
          id: string
          option_id: string | null
          pool_id: string
          text_response: string | null
          user_id: string
        }
        Insert: {
          created_at?: string | null
          id?: string
          option_id?: string | null
          pool_id: string
          text_response?: string | null
          user_id: string
        }
        Update: {
          created_at?: string | null
          id?: string
          option_id?: string | null
          pool_id?: string
          text_response?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "pool_responses_option_id_fkey"
            columns: ["pool_id", "option_id"]
            isOneToOne: false
            referencedRelation: "pool_options"
            referencedColumns: ["pool_id", "id"]
          },
          {
            foreignKeyName: "pool_responses_pool_id_fkey"
            columns: ["pool_id"]
            isOneToOne: false
            referencedRelation: "pools"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "pool_responses_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      pools: {
        Row: {
          allow_multiple: boolean
          allow_text_response: boolean
          created_at: string | null
          description: string | null
          event_id: string
          id: string
          question: string
          type: string
        }
        Insert: {
          allow_multiple?: boolean
          allow_text_response?: boolean
          created_at?: string | null
          description?: string | null
          event_id: string
          id?: string
          question: string
          type: string
        }
        Update: {
          allow_multiple?: boolean
          allow_text_response?: boolean
          created_at?: string | null
          description?: string | null
          event_id?: string
          id?: string
          question?: string
          type?: string
        }
        Relationships: [
          {
            foreignKeyName: "pools_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          avatar_color: string
          avatar_url: string | null
          created_at: string | null
          firstname: string | null
          id: string
          lastname: string | null
        }
        Insert: {
          avatar_color?: string
          avatar_url?: string | null
          created_at?: string | null
          firstname?: string | null
          id: string
          lastname?: string | null
        }
        Update: {
          avatar_color?: string
          avatar_url?: string | null
          created_at?: string | null
          firstname?: string | null
          id?: string
          lastname?: string | null
        }
        Relationships: []
      }
      push_tokens: {
        Row: {
          created_at: string
          platform: string
          token: string
          updated_at: string
          user_id: string
        }
        Insert: {
          created_at?: string
          platform?: string
          token: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          platform?: string
          token?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "push_tokens_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      reports: {
        Row: {
          answer_text: string | null
          created_at: string
          event_id: string | null
          id: string
          kind: string
          reason: string
          reported_user_id: string
          reporter_id: string
          status: string
        }
        Insert: {
          answer_text?: string | null
          created_at?: string
          event_id?: string | null
          id?: string
          kind: string
          reason: string
          reported_user_id: string
          reporter_id: string
          status?: string
        }
        Update: {
          answer_text?: string | null
          created_at?: string
          event_id?: string | null
          id?: string
          kind?: string
          reason?: string
          reported_user_id?: string
          reporter_id?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "reports_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reports_reported_user_id_fkey"
            columns: ["reported_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reports_reporter_id_fkey"
            columns: ["reporter_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      rsvps: {
        Row: {
          event_id: string
          id: string
          responded_at: string | null
          status: string
          user_id: string
        }
        Insert: {
          event_id: string
          id?: string
          responded_at?: string | null
          status: string
          user_id: string
        }
        Update: {
          event_id?: string
          id?: string
          responded_at?: string | null
          status?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "rsvps_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "rsvps_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      accept_join_request: {
        Args: { p_event_id: string; p_user_id: string }
        Returns: undefined
      }
      am_i_admin: { Args: never; Returns: boolean }
      approve_agent_candidate: { Args: { p_id: string }; Returns: string }
      approve_agent_proposal: { Args: { p_id: string }; Returns: undefined }
      block_user: { Args: { p_user_id: string }; Returns: undefined }
      can_read_party_whatsapp: {
        Args: { p_event_id: string }
        Returns: boolean
      }
      can_rsvp_to_event: { Args: { p_event_id: string }; Returns: boolean }
      count_event: { Args: { p_name: string }; Returns: undefined }
      create_party: {
        Args: {
          p_background_url: string
          p_category?: string
          p_category_other?: string
          p_description: string
          p_dresscode: string
          p_ends_at: string
          p_event_date: string
          p_extras?: Json
          p_id: string
          p_invite_code: string
          p_is_all_day?: boolean
          p_is_public: boolean
          p_lat: number
          p_lng: number
          p_location: string
          p_max_guests: number
          p_min_age?: number
          p_motto: string
          p_organizer_name?: string
          p_polls: Json
          p_price?: number
          p_questions: Json
          p_title: string
          p_website_title?: string
          p_website_url?: string
        }
        Returns: string
      }
      decline_join_request: {
        Args: { p_event_id: string; p_user_id: string }
        Returns: undefined
      }
      delete_self: { Args: never; Returns: undefined }
      discard_agent_candidate: { Args: { p_id: string }; Returns: undefined }
      email_account_status: { Args: { p_email: string }; Returns: string }
      get_agent_drafts: {
        Args: never
        Returns: {
          background_url: string
          description: string
          duplicate_title: string
          ends_at: string
          event_type: string
          id: string
          location: string
          organizer_name: string
          price: number
          source_url: string
          starts_at: string
          title: string
          website_url: string
        }[]
      }
      get_agent_event_details: {
        Args: { p_event_id: string }
        Returns: {
          cancelled_at: string
          going_count: number
          organizer_name: string
          source_url: string
        }[]
      }
      get_agent_proposals: {
        Args: never
        Returns: {
          changes: Json
          ends_at: string
          event_date: string
          event_id: string
          id: string
          kind: string
          location: string
          new_ends_at: string
          new_location: string
          new_price: number
          new_starts_at: string
          price: number
          source_url: string
          title: string
        }[]
      }
      get_agent_reports: {
        Args: never
        Returns: {
          event_date: string
          event_id: string
          report_count: number
          source_url: string
          title: string
        }[]
      }
      get_event_attendees: {
        Args: { p_event_id: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          lastname: string
          status: string
          user_id: string
        }[]
      }
      get_event_attendees_by_invite_code: {
        Args: { p_invite_code: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          lastname: string
          status: string
          user_id: string
        }[]
      }
      get_event_attendees_for_events: {
        Args: { p_event_ids: string[] }
        Returns: {
          avatar_color: string
          avatar_url: string
          event_id: string
          firstname: string
          lastname: string
          status: string
          user_id: string
        }[]
      }
      get_event_host: {
        Args: { p_event_id: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          lastname: string
        }[]
      }
      get_event_host_by_invite_code: {
        Args: { p_invite_code: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          lastname: string
        }[]
      }
      get_explore_parties: {
        Args: never
        Returns: {
          background_url: string
          category: string
          category_other: string
          ends_at: string
          event_date: string
          host_avatar_color: string
          host_avatar_url: string
          host_firstname: string
          host_id: string
          host_lastname: string
          id: string
          is_all_day: boolean
          is_exact: boolean
          is_public: boolean
          lat: number
          lng: number
          my_status: string
          title: string
        }[]
      }
      get_growth_stats: {
        Args: never
        Returns: {
          accounts: number
          activated: number
          guest_parties: number
          guest_starts: number
          logins_shown: number
          profiles: number
          returned: number
          shares: number
          week: string
        }[]
      }
      get_host_info_for_events: {
        Args: { p_event_ids: string[] }
        Returns: {
          avatar_color: string
          avatar_url: string
          event_id: string
          firstname: string
          lastname: string
        }[]
      }
      get_hosting_parties: {
        Args: never
        Returns: {
          background_url: string
          category: string
          category_other: string
          ends_at: string
          event_date: string
          host_avatar_color: string
          host_avatar_url: string
          host_firstname: string
          host_id: string
          host_lastname: string
          id: string
          is_all_day: boolean
          is_exact: boolean
          is_public: boolean
          lat: number
          lng: number
          my_status: string
          title: string
        }[]
      }
      get_my_blocked_users: {
        Args: never
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          id: string
          lastname: string
        }[]
      }
      get_my_parties: {
        Args: never
        Returns: {
          background_url: string
          category: string
          category_other: string
          ends_at: string
          event_date: string
          host_avatar_color: string
          host_avatar_url: string
          host_firstname: string
          host_id: string
          host_lastname: string
          id: string
          is_all_day: boolean
          is_exact: boolean
          is_public: boolean
          lat: number
          lng: number
          my_status: string
          title: string
        }[]
      }
      get_party_by_invite_code: {
        Args: { p_invite_code: string }
        Returns: {
          background_url: string
          description: string
          dresscode: string
          ends_at: string
          event_date: string
          host_id: string
          id: string
          invite_code: string
          max_guests: number
          motto: string
          price: number
          title: string
        }[]
      }
      get_party_preview: {
        Args: { p_event_id: string }
        Returns: {
          background_url: string | null
          description: string | null
          ends_at: string | null
          event_date: string | null
          is_public: boolean
          title: string | null
        }[]
      }
      get_profile_preview: {
        Args: { p_user_id: string }
        Returns: {
          avatar_url: string | null
          firstname: string | null
        }[]
      }
      get_party_detail: {
        Args: { p_event_id: string }
        Returns: {
          background_url: string
          category: string
          category_other: string
          description: string
          dresscode: string
          ends_at: string
          event_date: string
          floors: string[]
          genres: string[]
          host_avatar_color: string
          host_avatar_url: string
          host_firstname: string
          host_id: string
          host_lastname: string
          id: string
          image_urls: string[]
          is_all_day: boolean
          is_exact: boolean
          is_public: boolean
          lat: number
          lng: number
          location: string
          max_guests: number
          min_age: number
          motto: string
          my_status: string
          organizer_name: string
          price: number
          price_door: number
          price_early: number
          price_note: string
          schedule: Json
          ticket_url: string
          title: string
          website_title: string
          website_url: string
        }[]
      }
      get_party_guest_list: {
        Args: { p_event_id: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          lastname: string
          status: string
          user_id: string
        }[]
      }
      get_party_guests: {
        Args: { p_event_id: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          firstname: string
          lastname: string
          status: string
          user_id: string
        }[]
      }
      get_party_invite_code: { Args: { p_event_id: string }; Returns: string }
      get_party_join_requests: {
        Args: { p_event_id: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          created_at: string
          firstname: string
          lastname: string
          user_id: string
        }[]
      }
      get_party_poll_data: {
        Args: { p_event_id: string }
        Returns: {
          allow_multiple: boolean
          options: Json
          pool_id: string
          question: string
          responses: Json
          type: string
        }[]
      }
      get_party_polls: {
        Args: { p_event_id: string }
        Returns: {
          allow_multiple: boolean
          options: Json
          pool_id: string
          question: string
          text_responses: Json
          type: string
        }[]
      }
      get_party_pools_by_invite_code: {
        Args: { p_invite_code: string }
        Returns: Json
      }
      get_pool_responses_by_event: {
        Args: { p_event_id: string }
        Returns: {
          avatar_color: string
          avatar_url: string
          created_at: string
          firstname: string
          id: string
          lastname: string
          option_id: string
          pool_id: string
          text_response: string
          user_id: string
        }[]
      }
      get_public_parties: {
        Args: never
        Returns: {
          background_url: string
          category: string
          category_other: string
          ends_at: string
          event_date: string
          host_avatar_color: string
          host_avatar_url: string
          host_firstname: string
          host_id: string
          host_lastname: string
          id: string
          is_all_day: boolean
          is_exact: boolean
          is_public: boolean
          lat: number
          lng: number
          min_age: number
          my_status: string
          organizer_name: string
          price: number
          title: string
        }[]
      }
      get_public_party: { Args: { p_event_id: string }; Returns: Json }
      get_rsvp_counts_by_status: {
        Args: { p_event_id: string }
        Returns: {
          going_count: number
          maybe_count: number
          not_going_count: number
        }[]
      }
      get_rsvp_counts_by_status_by_invite_code: {
        Args: { p_invite_code: string }
        Returns: {
          going_count: number
          maybe_count: number
          not_going_count: number
        }[]
      }
      get_rsvp_counts_for_events: {
        Args: { p_event_ids: string[] }
        Returns: {
          attendee_count: number
          event_id: string
        }[]
      }
      is_party_member: { Args: { p_event_id: string }; Returns: boolean }
      keep_agent_event: { Args: { p_event_id: string }; Returns: undefined }
      party_has_room: {
        Args: { p_event_id: string; p_user_id: string }
        Returns: boolean
      }
      register_push_token: { Args: { p_token: string }; Returns: undefined }
      remove_agent_event: { Args: { p_event_id: string }; Returns: undefined }
      request_to_join: { Args: { p_event_id: string }; Returns: undefined }
      rsvp_is_open: { Args: { p_event_id: string }; Returns: boolean }
      set_single_pool_response: {
        Args: {
          p_option_id: string
          p_pool_id: string
          p_text_response: string
        }
        Returns: undefined
      }
      submit_report: {
        Args: {
          p_answer_text: string
          p_event_id: string
          p_kind: string
          p_reason: string
          p_reported_user_id: string
        }
        Returns: undefined
      }
      unblock_user: { Args: { p_user_id: string }; Returns: undefined }
      update_party: {
        Args: {
          p_background_url: string
          p_category?: string
          p_category_other?: string
          p_description: string
          p_dresscode: string
          p_ends_at: string
          p_event_date: string
          p_extras?: Json
          p_id: string
          p_is_all_day?: boolean
          p_is_public: boolean
          p_lat: number
          p_lng: number
          p_location: string
          p_max_guests: number
          p_min_age?: number
          p_motto: string
          p_organizer_name?: string
          p_polls: Json
          p_price?: number
          p_questions: Json
          p_title: string
          p_website_title?: string
          p_website_url?: string
        }
        Returns: undefined
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
