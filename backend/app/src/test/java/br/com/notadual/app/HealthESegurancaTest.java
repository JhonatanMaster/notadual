package br.com.notadual.app;

import br.com.notadual.app.diagnostico.ConsultaStatusSefazRunner;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.ApplicationContext;
import org.springframework.http.HttpHeaders;
import org.springframework.test.json.JsonCompareMode;
import org.springframework.test.web.servlet.MockMvc;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest(properties = "notadual.cors.origens-permitidas=https://app.exemplo.test")
@AutoConfigureMockMvc
@ExtendWith(OutputCaptureExtension.class)
class HealthESegurancaTest {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private ApplicationContext contexto;

    @Test
    void healthDevolveSoOStatus() throws Exception {
        mvc.perform(get("/actuator/health"))
                .andExpect(status().isOk())
                .andExpect(content().json("{\"status\":\"UP\"}", JsonCompareMode.STRICT));
    }

    @Test
    void outrosEndpointsDoActuatorNaoEstaoExpostos() throws Exception {
        mvc.perform(get("/actuator/env")).andExpect(status().isNotFound());
        mvc.perform(get("/actuator/beans")).andExpect(status().isNotFound());
        mvc.perform(get("/actuator/info")).andExpect(status().isNotFound());
    }

    @Test
    void respostasTrazemCabecalhosDeSeguranca() throws Exception {
        mvc.perform(get("/actuator/health"))
                .andExpect(header().string("X-Content-Type-Options", "nosniff"))
                .andExpect(header().string("X-Frame-Options", "DENY"))
                .andExpect(header().string("Referrer-Policy", "no-referrer"))
                .andExpect(header().string("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'"))
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(header().doesNotExist("Strict-Transport-Security"));
    }

    @Test
    void hstsSoEmHttps() throws Exception {
        mvc.perform(get("/actuator/health").secure(true))
                .andExpect(header().string("Strict-Transport-Security", "max-age=31536000; includeSubDomains"));
    }

    @Test
    void corsAceitaSoAOrigemConfigurada() throws Exception {
        mvc.perform(options("/qualquer")
                        .header(HttpHeaders.ORIGIN, "https://app.exemplo.test")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_HEADERS, "X-NotaDual-Ambiente"))
                .andExpect(status().isOk())
                .andExpect(header().string(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN, "https://app.exemplo.test"));

        mvc.perform(options("/qualquer")
                        .header(HttpHeaders.ORIGIN, "https://intruso.exemplo.test")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET"))
                .andExpect(status().isForbidden())
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }

    @Test
    void erroNaoExpoeDetalheInterno() throws Exception {
        mvc.perform(get("/nao-existe"))
                .andExpect(status().isNotFound())
                .andExpect(result -> assertThat(result.getResponse().getContentAsString())
                        .doesNotContain("Exception").doesNotContain("trace"));
    }

    @Test
    void diagnosticoDeStatusSefazFicaDesligadoPorPadrao() {
        assertThat(contexto.getBeansOfType(ConsultaStatusSefazRunner.class)).isEmpty();
    }

    /**
     * A java-nfe e a java-certificado usam java.util.logging e registram em INFO o XML e o CNPJ.
     * O Spring Boot liga a ponte do JUL para o SLF4J, e o application.yml corta esses pacotes em WARN.
     */
    @Test
    void logInfoDaJavaNfeNaoChegaAoConsole(CapturedOutput saida) {
        java.util.logging.Logger.getLogger("br.com.swconsultoria.certificado.CertificadoService")
                .info("CNPJ/CPF=MARCA-INFO-SENSIVEL");
        java.util.logging.Logger.getLogger("br.com.swconsultoria.nfe.Status").warning("MARCA-WARN-VISIVEL");

        assertThat(saida.getOut()).doesNotContain("MARCA-INFO-SENSIVEL").contains("MARCA-WARN-VISIVEL");
    }
}
