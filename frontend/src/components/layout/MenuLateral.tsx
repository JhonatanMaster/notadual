import { NavLink } from 'react-router'
import { PanelLeftClose, PanelLeftOpen } from 'lucide-react'
import { useAmbiente } from '@/ambiente/contexto'
import { NAVEGACAO, ehGrupo, type ItemNavegacao } from '@/rotas/navegacao'
import { cn } from '@/lib/utils'

interface MenuLateralProps {
  recolhido: boolean
  alternar: () => void
}

function LinkMenu({ item, recolhido }: { item: ItemNavegacao; recolhido: boolean }) {
  const { caminho } = useAmbiente()
  const { Icone } = item
  return (
    <NavLink
      to={caminho(item.caminho)}
      end
      title={recolhido ? item.rotulo : undefined}
      className={({ isActive }) =>
        cn(
          'flex items-center gap-2.5 rounded-md px-2.5 py-1.5 text-sm text-sidebar-foreground hover:bg-sidebar-accent',
          isActive && 'bg-sidebar-accent font-semibold text-sidebar-primary',
          recolhido && 'justify-center px-0',
        )
      }
    >
      <Icone aria-hidden="true" className="size-4 shrink-0" />
      <span className={cn(recolhido && 'sr-only')}>{item.rotulo}</span>
    </NavLink>
  )
}

/** Menu lateral recolhivel. Recolhido mostra so os icones, com o nome disponivel para leitor de tela. */
export function MenuLateral({ recolhido, alternar }: MenuLateralProps) {
  return (
    <aside
      className={cn(
        'sticky top-0 flex h-dvh shrink-0 flex-col border-r bg-sidebar transition-[width] in-data-[env=homolog]:top-8 in-data-[env=homolog]:h-[calc(100dvh-2rem)]',
        recolhido ? 'w-14' : 'w-60',
      )}
    >
      <div className={cn('flex h-14 items-center border-b px-3', recolhido ? 'justify-center' : 'justify-between')}>
        {!recolhido && <span className="text-base font-bold tracking-tight">NotaDual</span>}
        <button
          type="button"
          onClick={alternar}
          aria-expanded={!recolhido}
          aria-controls="menu-principal"
          aria-label={recolhido ? 'Expandir menu' : 'Recolher menu'}
          className="rounded-md p-1.5 text-muted-foreground hover:bg-sidebar-accent hover:text-foreground"
        >
          {recolhido ? <PanelLeftOpen aria-hidden="true" className="size-4" /> : <PanelLeftClose aria-hidden="true" className="size-4" />}
        </button>
      </div>

      <nav id="menu-principal" aria-label="Menu principal" className="flex-1 overflow-y-auto p-2">
        <ul className="space-y-0.5">
          {NAVEGACAO.map((entrada) =>
            ehGrupo(entrada) ? (
              <li key={entrada.caminho} className="pt-3">
                <span
                  className={cn(
                    'mb-1 flex items-center gap-2 px-2.5 text-xs font-semibold tracking-wide text-muted-foreground uppercase',
                    recolhido && 'sr-only',
                  )}
                >
                  {entrada.rotulo}
                </span>
                <ul className="space-y-0.5" aria-label={entrada.rotulo}>
                  {entrada.filhos.map((filho) => (
                    <li key={filho.caminho}>
                      <LinkMenu item={filho} recolhido={recolhido} />
                    </li>
                  ))}
                </ul>
              </li>
            ) : (
              <li key={entrada.caminho}>
                <LinkMenu item={entrada} recolhido={recolhido} />
              </li>
            ),
          )}
        </ul>
      </nav>
    </aside>
  )
}
