package br.com.notadual.app.diagnostico;

import br.com.notadual.app.config.SefazPropriedades;
import br.com.notadual.sefaz.CertificadoA1;
import br.com.notadual.sefaz.ConfiguracaoSefazFactory;
import br.com.notadual.sefaz.ServicoStatusSefaz;
import br.com.notadual.sefaz.StatusSefaz;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.util.Arrays;
import java.util.function.BiFunction;
import java.util.function.IntConsumer;
import java.util.function.UnaryOperator;

/**
 * Diagnostico de uma vez so. Consulta o status da SEFAZ de homologacao com o certificado real e encerra.
 *
 * E a etapa 2 do teste da VPS. So liga com notadual.diagnostico.status-sefaz igual a true e le o
 * certificado de NOTADUAL_CERT_ARQUIVO, a senha de NOTADUAL_CERT_SENHA e a UF de NOTADUAL_UF.
 * Imprime apenas titular, validade, cStat, xMotivo e latencia. Senha, bytes e caminho do certificado
 * nunca vao para o log.
 *
 * Codigo de saida 0 quando a SEFAZ responde cStat 107, 1 para outro cStat ou falha de comunicacao e
 * 2 para configuracao invalida, o que inclui variavel faltando, arquivo ilegivel, senha errada, PFX
 * invalido, certificado vencido e UF invalida. Assim quem opera a VPS sabe se mexe no servidor ou na rede.
 */
@Component
@ConditionalOnProperty(name = "notadual.diagnostico.status-sefaz", havingValue = "true")
public class ConsultaStatusSefazRunner implements ApplicationRunner {

    static final int SAIDA_EM_OPERACAO = 0;
    static final int SAIDA_FORA_DE_OPERACAO = 1;
    static final int SAIDA_CONFIGURACAO_INVALIDA = 2;

    private static final Logger log = LoggerFactory.getLogger(ConsultaStatusSefazRunner.class);

    private final SefazPropriedades propriedades;
    private final UnaryOperator<String> variaveis;
    private final BiFunction<ConfiguracaoSefazFactory, CertificadoA1, ServicoStatusSefaz> criarServico;
    private final IntConsumer encerrar;

    @Autowired
    public ConsultaStatusSefazRunner(SefazPropriedades propriedades, ConfigurableApplicationContext contexto) {
        this(propriedades, System::getenv, ServicoStatusSefaz::new,
                codigo -> System.exit(SpringApplication.exit(contexto, () -> codigo)));
    }

    ConsultaStatusSefazRunner(SefazPropriedades propriedades, UnaryOperator<String> variaveis,
                              BiFunction<ConfiguracaoSefazFactory, CertificadoA1, ServicoStatusSefaz> criarServico,
                              IntConsumer encerrar) {
        this.propriedades = propriedades;
        this.variaveis = variaveis;
        this.criarServico = criarServico;
        this.encerrar = encerrar;
    }

    @Override
    public void run(ApplicationArguments args) {
        encerrar.accept(executar());
    }

    int executar() {
        String arquivo = variaveis.apply("NOTADUAL_CERT_ARQUIVO");
        String senha = variaveis.apply("NOTADUAL_CERT_SENHA");
        String uf = variaveis.apply("NOTADUAL_UF");
        if (vazio(arquivo) || senha == null || vazio(uf)) {
            log.error("Diagnostico de status SEFAZ precisa de NOTADUAL_CERT_ARQUIVO, NOTADUAL_CERT_SENHA e NOTADUAL_UF");
            return SAIDA_CONFIGURACAO_INVALIDA;
        }

        byte[] pfx;
        try {
            pfx = Files.readAllBytes(Path.of(arquivo));
        } catch (IOException | RuntimeException e) {
            // O caminho pode revelar nome de cliente, por isso nao entra no log
            log.error("Nao foi possivel ler o arquivo indicado em NOTADUAL_CERT_ARQUIVO ({})", e.getClass().getSimpleName());
            return SAIDA_CONFIGURACAO_INVALIDA;
        }

        ConfiguracaoSefazFactory fabrica;
        CertificadoA1 certificado;
        try {
            fabrica = new ConfiguracaoSefazFactory(Path.of(propriedades.pastaSchemas()));
            // A variavel de ambiente ja chega como String. Daqui em diante a senha so circula como char[]
            certificado = CertificadoA1.carregar(pfx, senha.toCharArray());
        } catch (RuntimeException e) {
            // Senha errada ou PFX invalido e problema de configuracao, nao da SEFAZ, e o codigo 2 aponta isso
            log.error("Configuracao invalida. {}", e.getMessage());
            return SAIDA_CONFIGURACAO_INVALIDA;
        } finally {
            // O certificado aberto ja guarda a chave, entao a copia crua do PFX nao precisa ficar na memoria
            Arrays.fill(pfx, (byte) 0);
        }

        log.info("Certificado titular={} validade={}", certificado.titular(), certificado.validade());
        if (certificado.vencidoEm(Instant.now())) {
            log.error("Certificado vencido. A SEFAZ recusaria a conexao");
            return SAIDA_CONFIGURACAO_INVALIDA;
        }

        try {
            StatusSefaz status = criarServico.apply(fabrica, certificado).consultarStatusServico(uf);
            log.info("SEFAZ {} {} cStat={} xMotivo={} latencia={}ms", status.uf(), status.ambiente(),
                    status.cStat(), status.xMotivo(), status.tempoResposta().toMillis());
            return status.emOperacao() ? SAIDA_EM_OPERACAO : SAIDA_FORA_DE_OPERACAO;
        } catch (IllegalArgumentException e) {
            log.error("Configuracao invalida. {}", e.getMessage());
            return SAIDA_CONFIGURACAO_INVALIDA;
        } catch (RuntimeException e) {
            log.error("Falha na consulta de status. {}", e.getMessage());
            return SAIDA_FORA_DE_OPERACAO;
        }
    }

    private static boolean vazio(String valor) {
        return valor == null || valor.isBlank();
    }
}
