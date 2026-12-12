import { Ban, CircleCheck, CircleMinus, CircleQuestionMark, CircleX, Clock, FilePenLine, type LucideIcon } from 'lucide-react'

export type StatusDocumento = 'autorizada' | 'rejeitada' | 'pendente' | 'incerta' | 'cancelada' | 'denegada' | 'rascunho'

export interface DefinicaoStatus {
  rotulo: string
  Icone: LucideIcon
  /** Explicacao curta, usada como dica para quem nao conhece o termo fiscal. */
  descricao: string
  /** Classes de cor ligadas aos tokens status do index.css. */
  classes: string
}

/**
 * Mapa unico de status de documento. Toda tela usa este mapa pelo StatusBadge, para que o mesmo
 * status tenha sempre o mesmo texto, icone e cor.
 */
export const STATUS_DOCUMENTO: Record<StatusDocumento, DefinicaoStatus> = {
  autorizada: {
    rotulo: 'Autorizada',
    Icone: CircleCheck,
    descricao: 'A SEFAZ autorizou o uso. A nota tem valor fiscal.',
    classes: 'text-status-autorizada border-status-autorizada/40 bg-status-autorizada/10',
  },
  rejeitada: {
    rotulo: 'Rejeitada',
    Icone: CircleX,
    descricao: 'A SEFAZ recusou por erro no conteúdo. Pode ser corrigida e enviada de novo com o mesmo número.',
    classes: 'text-status-rejeitada border-status-rejeitada/40 bg-status-rejeitada/10',
  },
  pendente: {
    rotulo: 'Pendente',
    Icone: Clock,
    descricao: 'Na fila de envio ou aguardando a resposta da SEFAZ.',
    classes: 'text-status-pendente border-status-pendente/40 bg-status-pendente/10',
  },
  incerta: {
    rotulo: 'Incerta',
    Icone: CircleQuestionMark,
    descricao: 'A SEFAZ não respondeu a tempo. O sistema consulta a nota antes de qualquer reenvio.',
    classes: 'text-status-incerta border-status-incerta/40 bg-status-incerta/10',
  },
  cancelada: {
    rotulo: 'Cancelada',
    Icone: CircleMinus,
    descricao: 'Autorizada e depois cancelada por evento. Não tem mais valor fiscal.',
    classes: 'text-status-cancelada border-status-cancelada/40 bg-status-cancelada/10',
  },
  denegada: {
    rotulo: 'Denegada',
    Icone: Ban,
    descricao: 'A SEFAZ negou o uso por irregularidade cadastral. O número fica usado.',
    classes: 'text-status-denegada border-status-denegada/40 bg-status-denegada/10',
  },
  rascunho: {
    rotulo: 'Rascunho',
    Icone: FilePenLine,
    descricao: 'Ainda não enviada à SEFAZ.',
    classes: 'text-status-rascunho border-status-rascunho/40 bg-status-rascunho/10',
  },
}

export const LISTA_STATUS = Object.keys(STATUS_DOCUMENTO) as StatusDocumento[]
