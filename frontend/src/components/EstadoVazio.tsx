import type { LucideIcon } from 'lucide-react'
import type { ReactNode } from 'react'

interface EstadoVazioProps {
  Icone: LucideIcon
  titulo: string
  children?: ReactNode
}

/** Estado vazio padrao. Diz o que vai aparecer ali, em vez de mostrar uma area em branco. */
export function EstadoVazio({ Icone, titulo, children }: EstadoVazioProps) {
  return (
    <div className="flex flex-col items-center justify-center gap-3 rounded-xl border border-dashed bg-surface px-6 py-14 text-center">
      <div className="rounded-full bg-muted p-3">
        <Icone aria-hidden="true" className="size-6 text-muted-foreground" />
      </div>
      <h2 className="text-base font-semibold">{titulo}</h2>
      {children && <div className="max-w-md text-sm text-muted-foreground">{children}</div>}
    </div>
  )
}
