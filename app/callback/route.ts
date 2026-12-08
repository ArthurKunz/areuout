import { NextResponse } from 'next/server'
import { createServerClient } from '@supabase/ssr'
import { cookies } from 'next/headers'

export async function GET(request: Request) {
    const requestUrl = new URL(request.url)
    const token_hash = requestUrl.searchParams.get('token_hash')
    const type = requestUrl.searchParams.get('type')
    const code = requestUrl.searchParams.get('code')
    const cookieStore = await cookies()

    const supabase = createServerClient(
        process.env.NEXT_PUBLIC_SUPABASE_URL!,
        process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
        {
            cookies: {
                getAll() {
                    return cookieStore.getAll()
                },
                setAll(cookiesToSet) {
                    cookiesToSet.forEach(({ name, value, options }) =>
                        cookieStore.set(name, value, options)
                    )
                },
            },
        }
    )

    // Seit 2026-12-08 gibt es keine Web-App mehr: /callback bedient nur noch den Passwort-
    // Reset aus der iOS-App. Alles andere (ein alter Bestätigungs- oder Login-Link) endet
    // auf der Startseite, die nach der App fragt.
    if (token_hash && type === 'recovery') {
        const { error } = await supabase.auth.verifyOtp({ token_hash, type: 'recovery' })
        if (error) {
            console.error('Callback recovery error:', error)
            return NextResponse.redirect(`${requestUrl.origin}/forgot-password?error=expired`)
        }
        return NextResponse.redirect(`${requestUrl.origin}/forgot-password`)
    }

    if (code) {
        const { error } = await supabase.auth.exchangeCodeForSession(code)
        if (error) console.error('Callback exchange error:', error)
    }

    return NextResponse.redirect(`${requestUrl.origin}/`)
}
