import { cn } from '@/lib/utils'
import { STATUS_DOCUMENTO, type StatusDocumento } from '@/components/status/status-documento'

interface StatusBadgeProps {
  status: StatusDocumento
  className?: string
}

/**
 * Selo de status de documento com icone e texto.
 * Nunca so cor, porque daltonicos e leitores de tela nao distinguem status apenas pela cor.
 */
export function StatusBadge({ status, className }: StatusBadgeProps) {
  const { rotulo, Icone, descricao, classes } = STATUS_DOCUMENTO[status]
  return (
    <span
      data-status={status}
      title={descricao}
      className={cn(
        'inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-xs font-medium whitespace-nowrap',
        classes,
        className,
      )}
    >
      <Icone aria-hidden="true" className="size-3.5 shrink-0" />
      {rotulo}
    </span>
  )
}
