package br.com.notadual.app.arquitetura;

import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.junit.AnalyzeClasses;
import com.tngtech.archunit.junit.ArchTest;
import com.tngtech.archunit.lang.ArchRule;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;

/**
 * Garante no build que o app so fala com a SEFAZ pelo modulo sefaz-cliente.
 *
 * Se uma classe do app importar a java-nfe direto, ela recebe o objeto de configuracao sem a trava de
 * homologacao e reabre o risco de mandar documento para a producao. A regra cobre as classes de
 * producao do app, por isso os testes ficam de fora.
 */
@AnalyzeClasses(packages = "br.com.notadual.app", importOptions = ImportOption.DoNotIncludeTests.class)
class IsolamentoJavaNfeTest {

    @ArchTest
    static final ArchRule appNaoUsaAJavaNfe = noClasses()
            .that().resideInAPackage("br.com.notadual.app..")
            .should().dependOnClassesThat().resideInAnyPackage("br.com.swconsultoria..", "br.com.samuel..")
            .because("a java-nfe fica isolada no sefaz-cliente, que confere o ambiente antes da rede (ADR 0007)");
}
