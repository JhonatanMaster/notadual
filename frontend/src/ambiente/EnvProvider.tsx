import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react'
import { useLocation, useNavigate } from 'react-router'
import { ContextoAmbienteReact } from '@/ambiente/contexto'
import { ambienteDaRota, caminhoNoAmbiente, caminhoSemAmbiente, type Ambiente } from '@/lib/ambiente'

export const NOME_PRODUTO = 'NotaDual'
export const PREFIXO_TITULO_HOMOLOGACAO = '[HOMOLOG]'

/**
 * Le o ambiente da rota e aplica os sinais globais do modo homologacao.
 *
 * O atributo data-env no html liga a borda magenta pelo CSS, e o prefixo no titulo da aba avisa mesmo
 * quando a janela esta minimizada ou entre varias abas abertas.
 */
export function EnvProvider({ children }: { children: ReactNode }) {
  const { pathname, search, hash } = useLocation()
  const navigate = useNavigate()
  const ambiente = ambienteDaRota(pathname)
  const homologacao = ambiente === 'homologacao'
  const [titulo, setTitulo] = useState<string | null>(null)

  useEffect(() => {
    const html = document.documentElement
    if (homologacao) {
      html.dataset.env = 'homolog'
    } else {
      delete html.dataset.env
    }
    return () => {
      delete html.dataset.env
    }
  }, [homologacao])

  useEffect(() => {
    const base = titulo ? `${titulo} · ${NOME_PRODUTO}` : NOME_PRODUTO
    document.title = homologacao ? `${PREFIXO_TITULO_HOMOLOGACAO} ${base}` : base
  }, [homologacao, titulo])

  const caminhoAtual = caminhoSemAmbiente(pathname)

  const caminho = useCallback((destino: string) => caminhoNoAmbiente(ambiente, destino), [ambiente])

  const trocarAmbiente = useCallback(
    (destino: Ambiente) => {
      // Mantem a mesma tela no outro ambiente, para quem compara os dois lados
      navigate(`${caminhoNoAmbiente(destino, caminhoAtual)}${search}${hash}`)
    },
    [navigate, caminhoAtual, search, hash],
  )

  const valor = useMemo(
    () => ({ ambiente, homologacao, caminhoAtual, caminho, trocarAmbiente, definirTitulo: setTitulo }),
    [ambiente, homologacao, caminhoAtual, caminho, trocarAmbiente],
  )

  return <ContextoAmbienteReact.Provider value={valor}>{children}</ContextoAmbienteReact.Provider>
}
