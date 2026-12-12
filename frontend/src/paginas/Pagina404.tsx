import { Link } from 'react-router'
import { MapPinOff } from 'lucide-react'
import { useAmbiente, useTituloPagina } from '@/ambiente/contexto'
import { EstadoVazio } from '@/components/EstadoVazio'
import { Button } from '@/components/ui/button'

export function Pagina404() {
  useTituloPagina('Página não encontrada')
  const { caminho } = useAmbiente()
  return (
    <section aria-labelledby="titulo-pagina" className="space-y-6">
      <h1 id="titulo-pagina" className="text-2xl font-semibold tracking-tight">
        Página não encontrada
      </h1>
      <EstadoVazio Icone={MapPinOff} titulo="Este endereço não existe">
        <p>Confira o endereço ou volte para o início.</p>
        <Button asChild className="mt-4">
          <Link to={caminho('/')}>Ir para o início</Link>
        </Button>
      </EstadoVazio>
    </section>
  )
}
