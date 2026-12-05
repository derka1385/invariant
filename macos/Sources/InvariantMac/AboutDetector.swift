import SwiftUI

struct AboutDetector: View {
    static var title: String { tr("About the model", "À propos du modèle", "Om modellen") }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("AgentDoG-Step-Qwen3.5-0.8B").font(Typo.bodyStrong)
            Text(tr("AgentDoG is the optional risk detector for shared file changes. When configured, it looks at the proposed edit for risky behavior and can send it to an owner for review.",
                    "AgentDoG est le détecteur de risque facultatif pour les modifications de fichiers partagés. Lorsqu’il est configuré, il examine la modification proposée et peut la transmettre à un responsable pour examen.",
                    "AgentDoG är den valfria riskdetektorn för ändringar i delade filer. När den är konfigurerad granskar den den föreslagna ändringen och kan skicka den till en ägare för granskning."))
            Text(tr("Workspace rules are checked first. A favorable model assessment cannot override a blocked change or replace a required human approval. The model can miss risks or flag harmless edits.",
                    "Les règles de l’espace sont vérifiées en premier. Un avis favorable du modèle ne peut ni lever un blocage ni remplacer une approbation humaine obligatoire. Le modèle peut manquer des risques ou signaler des modifications sans danger.",
                    "Arbetsytans regler kontrolleras först. En positiv modellbedömning kan inte häva en blockering eller ersätta ett obligatoriskt mänskligt godkännande. Modellen kan missa risker eller flagga ofarliga ändringar."))
            Text(tr("This is the model used by the local AgentDoG adapter. Integrations shows the detector status for the current workspace.",
                    "Ce modèle est celui de l’adaptateur AgentDoG local. La page Intégrations indique l’état du détecteur dans l’espace actuel.",
                    "Den lokala AgentDoG-adaptern använder den här modellen. Integrationer visar detektorns status för den aktuella arbetsytan."))
        }
        .font(Typo.body)
        .foregroundStyle(Brand.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
