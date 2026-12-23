import {redirect} from 'next/navigation';
import {getSessionPerfil} from '@/lib/db/auth';
export default async function PendingPage() {
  const profile = await getSessionPerfil();
  if (!profile) redirect('/login');
  if (profile.aprobado !== false) redirect('/');
  return <main className="mx-auto max-w-md space-y-4 p-6">
    <h1 className="text-xl font-semibold">Acceso pendiente de aprobación</h1>
    <p>Tu cuenta está creada. Un administrador del establecimiento debe autorizar el acceso y asignarte un rol.</p>
    <form action="/auth/signout" method="post"><button className="underline">Cerrar sesión</button></form>
  </main>;
}
