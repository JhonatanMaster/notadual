import { useEffect } from 'react'
import { Link } from 'react-router'
import { ChevronRight, Monitor, Moon, Search, Sun } from 'lucide-react'
import { toast } from 'sonner'
import { ChaveAmbiente } from '@/ambiente/ChaveAmbiente'
import { useAmbiente } from '@/ambiente/contexto'
import { trilhaDo } from '@/rotas/navegacao'
import { useTema, type PreferenciaTema } from '@/tema/contexto'

const PROXIMO_TEMA: Record<PreferenciaTema, PreferenciaTema> = { sistema: 'claro', claro: 'escuro', escuro: 'sistema' }
const NOME_TEMA: Record<PreferenciaTema, string> = { sistema: 'do sistema', claro: 'claro', escuro: 'escuro' }

function avisarBuscaFutura() {
  toast.info('A busca rápida chega numa próxima fase.')
}

function Trilha() {
  const { caminhoAtual, caminho } = useAmbiente()
  const trilha = trilhaDo(caminhoAtual)
  return (
    <nav aria-label="Trilha de navegação" className="min-w-0">
      <ol className="flex items-center gap-1 text-sm text-muted-foreground">
        {trilha.map((parte, indice) => {
          const ultima = indice === trilha.length - 1
          return (
            <li key={`${parte.rotulo}-${indice}`} className="flex min-w-0 items-center gap-1">
              {indice > 0 && <ChevronRight aria-hidden="true" className="size-3.5 shrink-0" />}
              {ultima ? (
                <span aria-current="page" className="truncate font-medium text-foreground">
                  {parte.rotulo}
                </span>
              ) : parte.caminho ? (
                <Link to={caminho(parte.caminho)} className="truncate hover:text-foreground hover:underline">
                  {parte.rotulo}
                </Link>
              ) : (
                <span className="truncate">{parte.rotulo}</span>
              )}
            </li>
          )
        })}
      </ol>
    </nav>
  )
}

function BotaoTema() {
  const { preferencia, definirPreferencia } = useTema()
  const Icone = preferencia === 'claro' ? Sun : preferencia === 'escuro' ? Moon : Monitor
  const proximo = PROXIMO_TEMA[preferencia]
  return (
    <button
      type="button"
      onClick={() => definirPreferencia(proximo)}
      aria-label={`Tema ${NOME_TEMA[preferencia]}. Trocar para tema ${NOME_TEMA[proximo]}`}
      title={`Tema ${NOME_TEMA[preferencia]}`}
      className="rounded-md p-2 text-muted-foreground hover:bg-muted hover:text-foreground"
    >
      <Icone aria-hidden="true" className="size-4" />
    </button>
  )
}

/** Barra do topo com trilha, espaco da busca Ctrl+K, chave de ambiente e tema. */
export function Topo() {
  useEffect(() => {
    const aoTeclar = (evento: KeyboardEvent) => {
      if ((evento.ctrlKey || evento.metaKey) && evento.key.toLowerCase() === 'k') {
        evento.preventDefault()
        avisarBuscaFutura()
      }
    }
    window.addEventListener('keydown', aoTeclar)
    return () => window.removeEventListener('keydown', aoTeclar)
  }, [])

  return (
    <header className="sticky top-0 z-40 flex h-14 items-center gap-4 border-b bg-surface/95 px-4 backdrop-blur in-data-[env=homolog]:top-8">
      <div className="min-w-0 flex-1">
        <Trilha />
      </div>

      {/* TODO: trocar pelo menu de comandos com cmdk quando houver o que buscar */}
      <button
        type="button"
        onClick={avisarBuscaFutura}
        className="hidden items-center gap-2 rounded-md border bg-muted px-3 py-1.5 text-sm text-muted-foreground hover:text-foreground md:flex"
      >
        <Search aria-hidden="true" className="size-4" />
        <span>Buscar</span>
        <kbd className="rounded border bg-surface px-1.5 font-mono text-[0.7rem]">Ctrl K</kbd>
      </button>

      <ChaveAmbiente />
      <BotaoTema />
    </header>
  )
}
