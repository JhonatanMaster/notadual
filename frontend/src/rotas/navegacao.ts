import {
  Activity,
  BookOpen,
  FilePenLine,
  FilePlus2,
  FileText,
  Files,
  FolderOpen,
  House,
  Package,
  Receipt,
  Scale,
  Settings,
  Users,
  Zap,
  type LucideIcon,
} from 'lucide-react'

export interface ItemNavegacao {
  rotulo: string
  /** Caminho sem prefixo de ambiente. */
  caminho: string
  Icone: LucideIcon
  /** Texto do estado vazio da pagina enquanto a funcionalidade nao chega. */
  descricao?: string
  /** Fase do roteiro em que a tela ganha funcionalidade. */
  fase?: number
}

export interface GrupoNavegacao {
  rotulo: string
  /** Prefixo comum dos filhos, usado na trilha. */
  caminho: string
  Icone: LucideIcon
  filhos: ItemNavegacao[]
}

export type EntradaNavegacao = ItemNavegacao | GrupoNavegacao

export function ehGrupo(entrada: EntradaNavegacao): entrada is GrupoNavegacao {
  return 'filhos' in entrada
}

/** Menu lateral na ordem definida no desenho das telas. */
export const NAVEGACAO: EntradaNavegacao[] = [
  { rotulo: 'Início', caminho: '/', Icone: House },
  {
    rotulo: 'Documentos',
    caminho: '/documentos',
    Icone: Files,
    filhos: [
      { rotulo: 'NFe', caminho: '/documentos/nfe', Icone: FileText, fase: 8, descricao: 'As notas fiscais eletrônicas modelo 55 aparecem aqui.' },
      { rotulo: 'NFCe', caminho: '/documentos/nfce', Icone: Receipt, fase: 9, descricao: 'As notas de consumidor modelo 65 aparecem aqui.' },
      { rotulo: 'Rascunhos', caminho: '/documentos/rascunhos', Icone: FilePenLine, fase: 8, descricao: 'Notas começadas e ainda não emitidas ficam guardadas aqui.' },
    ],
  },
  { rotulo: 'Emitir', caminho: '/emitir', Icone: FilePlus2, fase: 8, descricao: 'Emissão de NFe em uma página, com cálculo de IBS e CBS e pendências antes do envio.' },
  { rotulo: 'Eventos', caminho: '/eventos', Icone: Zap, fase: 10, descricao: 'Cancelamento, carta de correção e inutilização.' },
  {
    rotulo: 'Cadastros',
    caminho: '/cadastros',
    Icone: FolderOpen,
    filhos: [
      { rotulo: 'Produtos', caminho: '/cadastros/produtos', Icone: Package, fase: 6, descricao: 'Produtos com NCM, cClassTrib e regras de tributação.' },
      { rotulo: 'Destinatários', caminho: '/cadastros/destinatarios', Icone: Users, fase: 6, descricao: 'Clientes e destinatários das notas.' },
      { rotulo: 'Naturezas de operação', caminho: '/cadastros/naturezas-operacao', Icone: BookOpen, fase: 6, descricao: 'Naturezas de operação com CFOP e finalidade.' },
      { rotulo: 'Regras tributárias', caminho: '/cadastros/regras-tributarias', Icone: Scale, fase: 7, descricao: 'Regras de IBS, CBS e IS com simulador de cálculo.' },
    ],
  },
  { rotulo: 'Status SEFAZ', caminho: '/status-sefaz', Icone: Activity, fase: 8, descricao: 'Situação dos serviços da SEFAZ por UF, com latência e último cStat.' },
  { rotulo: 'Configurações', caminho: '/configuracoes', Icone: Settings, fase: 5, descricao: 'Empresa, certificado A1, CSC, séries e usuários.' },
]

/** Todas as telas navegaveis, sem os grupos. */
export const PAGINAS: ItemNavegacao[] = NAVEGACAO.flatMap((entrada) => (ehGrupo(entrada) ? entrada.filhos : [entrada]))

/** Trilha de navegacao do caminho, do mais geral ao mais especifico. */
export function trilhaDo(caminho: string): { rotulo: string; caminho?: string }[] {
  const inicio = { rotulo: 'Início', caminho: '/' }
  if (caminho === '/') {
    return [{ rotulo: 'Início' }]
  }
  for (const entrada of NAVEGACAO) {
    if (ehGrupo(entrada)) {
      const filho = entrada.filhos.find((item) => item.caminho === caminho)
      if (filho) {
        return [inicio, { rotulo: entrada.rotulo }, { rotulo: filho.rotulo }]
      }
    } else if (entrada.caminho === caminho) {
      return [inicio, { rotulo: entrada.rotulo }]
    }
  }
  return [inicio, { rotulo: 'Página não encontrada' }]
}
