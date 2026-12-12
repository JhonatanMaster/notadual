/**
 * Ambiente escolhido pela rota.
 *
 * Producao usa as rotas normais e homologacao usa o prefixo /h. A rota e a fonte da verdade no
 * navegador porque um link copiado ou um favorito leva o ambiente junto, sem depender de estado
 * guardado. O servidor confere o header e decide o tpAmb pelo banco, nunca pelo navegador.
 */
export type Ambiente = 'producao' | 'homologacao'

export const PREFIXO_HOMOLOGACAO = '/h'

export function ambienteDaRota(pathname: string): Ambiente {
  return pathname === PREFIXO_HOMOLOGACAO || pathname.startsWith(`${PREFIXO_HOMOLOGACAO}/`)
    ? 'homologacao'
    : 'producao'
}

/** Caminho sem o prefixo do ambiente, sempre comecando com barra. */
export function caminhoSemAmbiente(pathname: string): string {
  if (ambienteDaRota(pathname) === 'producao') {
    return pathname || '/'
  }
  const resto = pathname.slice(PREFIXO_HOMOLOGACAO.length)
  return resto === '' ? '/' : resto
}

/** Monta o caminho equivalente no ambiente pedido. */
export function caminhoNoAmbiente(ambiente: Ambiente, caminho: string): string {
  const base = caminho.startsWith('/') ? caminho : `/${caminho}`
  if (ambiente === 'producao') {
    return base
  }
  return base === '/' ? PREFIXO_HOMOLOGACAO : `${PREFIXO_HOMOLOGACAO}${base}`
}

export const NOME_AMBIENTE: Record<Ambiente, string> = {
  producao: 'Produção',
  homologacao: 'Homologação',
}
