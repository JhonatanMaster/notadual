package br.com.notadual.sefaz;

import br.com.swconsultoria.nfe.Nfe;
import br.com.swconsultoria.nfe.dom.ConfiguracoesNfe;
import br.com.swconsultoria.nfe.dom.enuns.AmbienteEnum;
import br.com.swconsultoria.nfe.dom.enuns.DocumentoEnum;
import br.com.swconsultoria.nfe.exception.NfeException;
import br.com.swconsultoria.nfe.schemas.TRetConsStatServ;

import java.time.Duration;
import java.util.Objects;
import java.util.function.LongSupplier;

/**
 * Consulta de status do servico de NFe (NfeStatusServico4) na SEFAZ de homologacao.
 *
 * E a primeira chamada real com o certificado e serve para provar que o servidor alcanca a SEFAZ com
 * TLS mutuo antes de qualquer emissao.
 */
public final class ServicoStatusSefaz {

    /** Ponto de troca da chamada de rede, para testar o mapeamento sem SEFAZ. */
    @FunctionalInterface
    interface ChamadaStatus {
        TRetConsStatServ executar(ConfiguracoesNfe configuracao) throws NfeException;
    }

    private final ConfiguracaoSefazFactory fabrica;
    private final CertificadoA1 certificado;
    private final ChamadaStatus chamada;
    private final LongSupplier relogioNanos;

    public ServicoStatusSefaz(ConfiguracaoSefazFactory fabrica, CertificadoA1 certificado) {
        this(fabrica, certificado, configuracao -> Nfe.statusServico(configuracao, DocumentoEnum.NFE), System::nanoTime);
    }

    ServicoStatusSefaz(ConfiguracaoSefazFactory fabrica, CertificadoA1 certificado, ChamadaStatus chamada,
                       LongSupplier relogioNanos) {
        this.fabrica = Objects.requireNonNull(fabrica, "fabrica");
        this.certificado = Objects.requireNonNull(certificado, "certificado");
        this.chamada = Objects.requireNonNull(chamada, "chamada");
        this.relogioNanos = Objects.requireNonNull(relogioNanos, "relogioNanos");
    }

    /**
     * Consulta o status do servico de NFe da UF em homologacao.
     *
     * @param uf sigla da UF, por exemplo SP
     * @return cStat, xMotivo e tempo de resposta
     */
    public StatusSefaz consultarStatusServico(String uf) {
        ConfiguracoesNfe configuracao = fabrica.criar(certificado, uf, AmbienteSefaz.HOMOLOGACAO);
        long inicio = relogioNanos.getAsLong();
        TRetConsStatServ retorno = chamarEmHomologacao(chamada, configuracao);
        Duration tempo = Duration.ofNanos(relogioNanos.getAsLong() - inicio);
        if (retorno == null) {
            throw new SefazClienteException("A SEFAZ " + configuracao.getEstado() + " nao devolveu retorno", null);
        }
        // Retorno de outro ambiente indica URL ou configuracao trocada, e o resultado nao pode ser aceito
        if (!AmbienteSefaz.HOMOLOGACAO.tpAmb().equals(retorno.getTpAmb())) {
            throw new SefazClienteException("A SEFAZ " + configuracao.getEstado() + " respondeu com tpAmb "
                    + retorno.getTpAmb() + ", diferente de homologacao", null);
        }
        return new StatusSefaz(configuracao.getEstado().name(), AmbienteSefaz.HOMOLOGACAO,
                retorno.getCStat(), retorno.getXMotivo(), tempo);
    }

    /**
     * Confere o ambiente imediatamente antes da rede e so entao executa a chamada.
     *
     * A fabrica ja recusa producao, mas o objeto da java-nfe e mutavel. Conferir de novo aqui garante que
     * nenhuma alteracao feita entre a criacao e o envio leve um documento para a producao.
     *
     * @param chamada chamada de rede
     * @param configuracao configuracao que vai para a java-nfe
     * @return retorno da SEFAZ
     */
    static TRetConsStatServ chamarEmHomologacao(ChamadaStatus chamada, ConfiguracoesNfe configuracao) {
        if (configuracao.getAmbiente() != AmbienteEnum.HOMOLOGACAO) {
            throw new AmbienteNaoPermitidoException(configuracao.getAmbiente());
        }
        try {
            return chamada.executar(configuracao);
        } catch (NfeException e) {
            throw new SefazClienteException("Falha na consulta de status da SEFAZ " + configuracao.getEstado()
                    + ". " + e.getMessage(), e);
        } catch (RuntimeException e) {
            // Erros internos do axis2 e do TLS podem trazer detalhes do keystore, entao so o tipo vai na mensagem
            throw new SefazClienteException("Falha inesperada na consulta de status da SEFAZ " + configuracao.getEstado()
                    + " (" + e.getClass().getSimpleName() + ")", e);
        }
    }
}
