import { FlaskConical } from 'lucide-react'

/**
 * Faixa fixa de 32px no topo enquanto o sistema estiver em homologacao.
 * Nao tem botao de fechar de proposito. O aviso precisa ficar na tela o tempo todo.
 */
export function FaixaHomologacao() {
  return (
    <div
      role="note"
      aria-label="Ambiente de homologação"
      data-testid="faixa-homologacao"
      className="fixed inset-x-0 top-0 z-50 flex h-8 items-center justify-center gap-2 bg-env-homolog-faixa-bg px-4 text-xs font-semibold tracking-wide text-env-homolog-faixa-fg"
    >
      <FlaskConical aria-hidden="true" className="size-4 shrink-0" />
      <span className="truncate">HOMOLOGAÇÃO · Ambiente de testes da SEFAZ. Notas emitidas aqui não têm valor fiscal.</span>
    </div>
  )
}
