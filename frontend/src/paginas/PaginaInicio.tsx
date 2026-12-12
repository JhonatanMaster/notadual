import { useTituloPagina } from '@/ambiente/contexto'
import { StatusBadge } from '@/components/status/StatusBadge'
import { LISTA_STATUS, STATUS_DOCUMENTO } from '@/components/status/status-documento'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

export function PaginaInicio() {
  useTituloPagina('Início')
  return (
    <section aria-labelledby="titulo-pagina" className="space-y-6">
      <div className="space-y-1">
        <h1 id="titulo-pagina" className="text-2xl font-semibold tracking-tight">
          Início
        </h1>
        <p className="text-sm text-muted-foreground">
          O painel com notas autorizadas, rejeitadas, pendentes e a situação da SEFAZ por UF chega junto com a
          emissão. Por enquanto, veja a legenda de status usada em todo o sistema.
        </p>
      </div>

      <div className="rounded-xl border bg-surface">
        <Table>
          <caption className="sr-only">Legenda dos status de documento</caption>
          <TableHeader>
            <TableRow>
              <TableHead className="w-40">Status</TableHead>
              <TableHead>O que significa</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {LISTA_STATUS.map((status) => (
              <TableRow key={status}>
                <TableCell>
                  <StatusBadge status={status} />
                </TableCell>
                <TableCell className="whitespace-normal text-muted-foreground">{STATUS_DOCUMENTO[status].descricao}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </div>
    </section>
  )
}
