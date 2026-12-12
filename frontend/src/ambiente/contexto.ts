import { createContext, useContext, useEffect } from 'react'
import type { Ambiente } from '@/lib/ambiente'

export interface ContextoAmbiente {
  ambiente: Ambiente
  homologacao: boolean
  /** Caminho atual sem o prefixo do ambiente, usado na trilha e na troca de ambiente. */
  caminhoAtual: string
  /** Caminho de destino no ambiente atual, para todo link interno manter o ambiente. */
  caminho: (destino: string) => string
  trocarAmbiente: (destino: Ambiente) => void
  definirTitulo: (titulo: string | null) => void
}

export const ContextoAmbienteReact = createContext<ContextoAmbiente | null>(null)

export function useAmbiente(): ContextoAmbiente {
  const contexto = useContext(ContextoAmbienteReact)
  if (!contexto) {
    throw new Error('useAmbiente precisa estar dentro de EnvProvider')
  }
  return contexto
}

/** Define o titulo da aba enquanto a pagina estiver na tela. O EnvProvider acrescenta o ambiente. */
export function useTituloPagina(titulo: string) {
  const { definirTitulo } = useAmbiente()
  useEffect(() => {
    definirTitulo(titulo)
    return () => definirTitulo(null)
  }, [titulo, definirTitulo])
}
