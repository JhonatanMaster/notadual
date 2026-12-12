import { useState } from 'react'
import { Button } from '@/components/ui/button'
import {
  Dialog,
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog'
import { useAmbiente } from '@/ambiente/contexto'
import { NOME_AMBIENTE, type Ambiente } from '@/lib/ambiente'
import { cn } from '@/lib/utils'

const TEXTOS: Record<Ambiente, { titulo: string; descricao: string; confirmar: string; cancelar: string }> = {
  homologacao: {
    titulo: 'Entrar no ambiente de homologação?',
    descricao:
      'Homologação é o ambiente de testes da SEFAZ. Os dados ficam num banco separado e as notas emitidas lá não têm valor fiscal. Enquanto estiver nele, a tela fica com faixa e borda magenta.',
    confirmar: 'Ir para homologação',
    cancelar: 'Cancelar',
  },
  producao: {
    titulo: 'Voltar para produção?',
    descricao:
      'Em produção, toda nota autorizada tem valor fiscal e gera obrigação tributária para a empresa. Confira se terminou os testes antes de continuar.',
    confirmar: 'Voltar para produção',
    cancelar: 'Continuar em homologação',
  },
}

/**
 * Chave de ambiente do topo. A troca sempre passa por confirmacao, porque um clique sem querer poderia
 * levar alguem a emitir nota real achando que esta testando, ou o contrario.
 */
export function ChaveAmbiente() {
  const { ambiente, trocarAmbiente } = useAmbiente()
  const [destino, setDestino] = useState<Ambiente | null>(null)
  const textos = destino ? TEXTOS[destino] : null

  const opcoes: Ambiente[] = ['producao', 'homologacao']

  return (
    <>
      <div role="group" aria-label="Ambiente" className="inline-flex rounded-lg border bg-muted p-0.5">
        {opcoes.map((opcao) => {
          const ativo = opcao === ambiente
          return (
            <button
              key={opcao}
              type="button"
              aria-pressed={ativo}
              onClick={() => !ativo && setDestino(opcao)}
              className={cn(
                'rounded-md px-2.5 py-1 text-xs font-medium transition-colors',
                ativo && opcao === 'producao' && 'bg-surface text-foreground shadow-sm',
                ativo && opcao === 'homologacao' && 'bg-env-homolog-faixa-bg text-env-homolog-faixa-fg shadow-sm',
                !ativo && 'text-muted-foreground hover:text-foreground',
              )}
            >
              {NOME_AMBIENTE[opcao]}
            </button>
          )
        })}
      </div>

      <Dialog open={destino !== null} onOpenChange={(aberto) => !aberto && setDestino(null)}>
        {textos && destino && (
          <DialogContent showCloseButton={false}>
            <DialogHeader>
              <DialogTitle>{textos.titulo}</DialogTitle>
              <DialogDescription>{textos.descricao}</DialogDescription>
            </DialogHeader>
            <DialogFooter>
              <DialogClose asChild>
                <Button variant="outline">{textos.cancelar}</Button>
              </DialogClose>
              <Button
                onClick={() => {
                  setDestino(null)
                  trocarAmbiente(destino)
                }}
              >
                {textos.confirmar}
              </Button>
            </DialogFooter>
          </DialogContent>
        )}
      </Dialog>
    </>
  )
}
