package br.com.notadual.sefaz;

import br.com.swconsultoria.certificado.exception.CertificadoException;
import br.com.swconsultoria.nfe.dom.ConfiguracoesNfe;
import br.com.swconsultoria.nfe.dom.enuns.AmbienteEnum;
import br.com.swconsultoria.nfe.dom.enuns.EstadosEnum;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.ZoneId;
import java.util.Arrays;
import java.util.Locale;
import java.util.Objects;

/**
 * Monta a configuracao da java-nfe a partir do certificado, da UF, do ambiente e da pasta de schemas.
 *
 * E a unica porta de entrada para a configuracao da biblioteca, por isso e aqui que a producao fica
 * bloqueada enquanto o produto nao estiver pronto para emitir com valor fiscal.
 *
 * Os metodos criar ficam visiveis so dentro do pacote para que nenhum outro modulo receba o objeto
 * mutavel da java-nfe e o leve para a rede sem passar pela trava dos servicos deste pacote.
 */
public final class ConfiguracaoSefazFactory {

    /** Fuso usado pela SEFAZ nos horarios de retorno e pelo dhEmi. */
    private static final ZoneId FUSO_BRASILIA = ZoneId.of("America/Sao_Paulo");

    /** Tempo maximo de conexao e de leitura em milissegundos, para nao prender a thread numa SEFAZ lenta. */
    private static final int TIMEOUT_MILISSEGUNDOS = 30_000;

    private final Path pastaSchemas;

    /**
     * @param pastaSchemas pasta com os XSD do pacote de liberacao em uso, por exemplo schemas/PL_010h
     */
    public ConfiguracaoSefazFactory(Path pastaSchemas) {
        Objects.requireNonNull(pastaSchemas, "pastaSchemas");
        if (!Files.isDirectory(pastaSchemas)) {
            throw new IllegalArgumentException("Pasta de schemas nao encontrada: " + pastaSchemas.toAbsolutePath());
        }
        this.pastaSchemas = pastaSchemas.toAbsolutePath().normalize();
    }

    /**
     * Abre o PFX e monta a configuracao.
     *
     * O ambiente e conferido antes de abrir o certificado, e a senha e zerada em qualquer caso.
     *
     * @param pfx bytes do PFX
     * @param senha senha do PFX, zerada antes de o metodo retornar
     * @param uf sigla da UF do emitente, por exemplo SP
     * @param ambiente ambiente da SEFAZ
     * @return configuracao pronta para a java-nfe
     */
    ConfiguracoesNfe criar(byte[] pfx, char[] senha, String uf, AmbienteSefaz ambiente) {
        try {
            exigirHomologacao(ambiente);
            return criar(CertificadoA1.carregar(pfx, senha), uf, ambiente);
        } finally {
            if (senha != null) {
                Arrays.fill(senha, '\0');
            }
        }
    }

    /**
     * Monta a configuracao com um certificado ja aberto.
     *
     * @param certificado certificado A1 aberto
     * @param uf sigla da UF do emitente
     * @param ambiente ambiente da SEFAZ
     * @return configuracao pronta para a java-nfe
     */
    ConfiguracoesNfe criar(CertificadoA1 certificado, String uf, AmbienteSefaz ambiente) {
        Objects.requireNonNull(certificado, "certificado");
        exigirHomologacao(ambiente);
        EstadosEnum estado = estado(uf);
        try {
            ConfiguracoesNfe configuracao = ConfiguracoesNfe.criarConfiguracoes(
                    estado, AmbienteEnum.HOMOLOGACAO, certificado.certificado(), pastaSchemas.toString(), FUSO_BRASILIA);
            configuracao.setTimeout(TIMEOUT_MILISSEGUNDOS);
            return configuracao;
        } catch (CertificadoException e) {
            throw new SefazClienteException("Configuracao da SEFAZ recusada. " + e.getMessage(), e);
        }
    }

    public Path pastaSchemas() {
        return pastaSchemas;
    }

    private static void exigirHomologacao(AmbienteSefaz ambiente) {
        Objects.requireNonNull(ambiente, "ambiente");
        // TODO: liberar a producao na fase 16, com o tpAmb vindo do datasource e nunca do navegador
        if (ambiente != AmbienteSefaz.HOMOLOGACAO) {
            throw new AmbienteNaoPermitidoException(ambiente);
        }
    }

    static EstadosEnum estado(String uf) {
        if (uf == null || uf.isBlank()) {
            throw new IllegalArgumentException("UF nao informada");
        }
        try {
            return EstadosEnum.valueOf(uf.trim().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException e) {
            throw new IllegalArgumentException("UF invalida: " + uf, e);
        }
    }
}
