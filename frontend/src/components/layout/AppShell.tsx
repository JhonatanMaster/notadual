import { useState } from 'react'
import { Outlet } from 'react-router'
import { FaixaHomologacao } from '@/ambiente/FaixaHomologacao'
import { useAmbiente } from '@/ambiente/contexto'
import { MenuLateral } from '@/components/layout/MenuLateral'
import { Topo } from '@/components/layout/Topo'
import { Toaster } from '@/components/ui/sonner'
import { cn } from '@/lib/utils'

const CHAVE_MENU_RECOLHIDO = 'notadual-menu-recolhido'

function menuRecolhidoSalvo(): boolean {
  try {
    return window.localStorage.getItem(CHAVE_MENU_RECOLHIDO) === '1'
  } catch {
    return false
  }
}

/** Casca da aplicacao com menu lateral, topo, area de conteudo e sinais do modo homologacao. */
export function AppShell() {
  const { homologacao } = useAmbiente()
  const [recolhido, setRecolhido] = useState(menuRecolhidoSalvo)

  const alternarMenu = () => {
    setRecolhido((atual) => {
      const novo = !atual
      try {
        window.localStorage.setItem(CHAVE_MENU_RECOLHIDO, novo ? '1' : '0')
      } catch {
        // Sem armazenamento o menu volta aberto na proxima visita
      }
      return novo
    })
  }

  return (
    <>
      <a
        href="#conteudo"
        className="sr-only z-[70] rounded-md bg-primary px-3 py-2 text-primary-foreground focus:not-sr-only focus:fixed focus:top-2 focus:left-2"
      >
        Pular para o conteúdo
      </a>

      {homologacao && <FaixaHomologacao />}

      <div className={cn('flex min-h-dvh', homologacao && 'pt-8')}>
        <MenuLateral recolhido={recolhido} alternar={alternarMenu} />
        <div className="flex min-w-0 flex-1 flex-col">
          <Topo />
          <main id="conteudo" tabIndex={-1} className="flex-1 p-6 focus:outline-none">
            <Outlet />
          </main>
        </div>
      </div>

      <Toaster position="bottom-right" />
    </>
  )
}
