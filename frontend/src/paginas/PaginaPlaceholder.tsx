import { useTituloPagina } from '@/ambiente/contexto'
import { EstadoVazio } from '@/components/EstadoVazio'
import type { ItemNavegacao } from '@/rotas/navegacao'

/** Pagina de um item do menu que ainda nao tem funcionalidade. */
export function PaginaPlaceholder({ item }: { item: ItemNavegacao }) {
  useTituloPagina(item.rotulo)
  return (
    <section aria-labelledby="titulo-pagina" className="space-y-6">
      <h1 id="titulo-pagina" className="text-2xl font-semibold tracking-tight">
        {item.rotulo}
      </h1>
      <EstadoVazio Icone={item.Icone} titulo="Nada por aqui ainda">
        <p>{item.descricao}</p>
        {item.fase && <p className="mt-2">Esta tela ganha funcionalidade na fase {item.fase} do roteiro.</p>}
      </EstadoVazio>
    </section>
  )
}
