import { redirect } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase/server'

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  return (
    <div className="flex min-h-screen bg-gray-50">
      <aside className="w-56 bg-white border-r flex flex-col p-4 shrink-0">
        <div className="text-lg font-bold text-blue-700 mb-8">Factur-Simple</div>
        <nav className="space-y-1 flex-1 text-sm">
          <Link href="/dashboard"   className="block px-3 py-2 rounded hover:bg-gray-100">Tableau de bord</Link>
          <Link href="/invoices/new" className="block px-3 py-2 rounded hover:bg-gray-100">Nouvelle facture</Link>
          <Link href="/clients"     className="block px-3 py-2 rounded hover:bg-gray-100">Clients</Link>
          <Link href="/products"    className="block px-3 py-2 rounded hover:bg-gray-100">Produits</Link>
        </nav>
        <Link href="/settings" className="block px-3 py-2 rounded hover:bg-gray-100 text-sm text-gray-600">
          Paramètres
        </Link>
      </aside>
      <main className="flex-1 p-8 overflow-auto">{children}</main>
    </div>
  )
}
