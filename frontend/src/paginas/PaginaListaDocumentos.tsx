import { Search } from 'lucide-react'
import { useTituloPagina } from '@/ambiente/contexto'
import { EstadoVazio } from '@/components/EstadoVazio'
import { Input } from '@/components/ui/input'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import type { ItemNavegacao } from '@/rotas/navegacao'

/** Lista de documentos ainda sem dados. Ja mostra as colunas para o usuario saber o que vem ali. */
export function PaginaListaDocumentos({ item }: { item: ItemNavegacao }) {
  useTituloPagina(item.rotulo)
  return (
    <section aria-labelledby="titulo-pagina" className="space-y-6">
      <h1 id="titulo-pagina" className="text-2xl font-semibold tracking-tight">
        {item.rotulo}
      </h1>

      <div className="relative max-w-sm">
        <Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-2.5 size-4 -translate-y-1/2 text-muted-foreground" />
        <Input
          type="search"
          aria-label="Filtrar documentos"
          placeholder="Número, chave ou destinatário"
          className="pl-8"
          disabled
        />
      </div>

      <div className="rounded-xl border bg-surface">
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>Número</TableHead>
              <TableHead>Destinatário</TableHead>
              <TableHead>Emissão</TableHead>
              <TableHead className="text-right">Valor</TableHead>
              <TableHead>Status</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            <TableRow className="hover:bg-transparent">
              <TableCell colSpan={5} className="p-4">
                <EstadoVazio Icone={item.Icone} titulo="Nenhum documento ainda">
                  <p>{item.descricao}</p>
                  {item.fase && <p className="mt-2">A emissão chega na fase {item.fase} do roteiro.</p>}
                </EstadoVazio>
              </TableCell>
            </TableRow>
          </TableBody>
        </Table>
      </div>
    </section>
  )
}
