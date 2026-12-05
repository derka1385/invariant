extension Destination {
    var guide: String {
        switch self {
        case .overview:
            tr("Start here to check whether the workspace can publish. See changes waiting for review, recent decisions and who is connected.",
               "Commence ici pour vérifier si l’espace peut publier. Consulte les modifications en attente, les décisions récentes et les membres connectés.",
               "Börja här för att se om arbetsytan kan publicera. Se ändringar som väntar på granskning, senaste beslut och vilka som är anslutna.")
        case .workspaces:
            tr("Create a shared workspace on this Mac, join using an invitation, or reopen a workspace you already belong to. Each workspace has its own policy and audit log.",
               "Crée un espace partagé sur ce Mac, rejoins-en un avec une invitation ou rouvre un espace dont tu fais déjà partie. Chaque espace a sa propre politique et son journal d’audit.",
               "Skapa en delad arbetsyta på den här Macen, gå med via en inbjudan eller öppna en arbetsyta som du redan tillhör. Varje arbetsyta har sin egen policy och granskningslogg.")
        case .members:
            tr("See the people and devices in this workspace. Owners can pause a member’s device and use teams in Policy Builder to apply the same rules to several members.",
               "Consulte les membres et appareils de cet espace. Les responsables peuvent suspendre un appareil et utiliser les équipes dans la politique de publication pour appliquer les mêmes règles à plusieurs membres.",
               "Se personer och enheter i arbetsytan. Ägare kan pausa en medlems enhet och använda team i policyverktyget för att tillämpa samma regler på flera medlemmar.")
        case .agents:
            tr("Check which AI agent identities the host knows, who owns them and when their temporary permissions expire. The workspace host must support agent governance.",
               "Vérifie quelles identités d’agents IA l’hôte reconnaît, à qui elles appartiennent et quand leurs autorisations temporaires expirent. L’hôte doit prendre en charge la gestion des agents.",
               "Se vilka AI-agentidentiteter värden känner till, vem som äger dem och när deras tillfälliga behörigheter löper ut. Arbetsytans värd måste stödja agentstyrning.")
        case .policy:
            tr("Owners can choose who may create, edit or delete files, and which paths need approval or must be blocked. Use Check and preview on an example change before activating a revision.",
               "Les responsables choisissent qui peut créer, modifier ou supprimer des fichiers, et quels chemins exigent une approbation ou doivent être bloqués. Utilise Vérifier et prévisualiser sur un exemple avant d’activer une révision.",
               "Ägare kan välja vem som får skapa, ändra eller ta bort filer och vilka sökvägar som kräver godkännande eller ska blockeras. Använd Kontrollera och förhandsgranska på en exempeländring innan du aktiverar en revision.")
        case .approvals:
            tr("Open Diff to see the exact edit a rule held for review. Owners can approve that version or reject it so it stays on the sender’s Mac.",
               "Ouvre Diff pour voir la modification exacte qu’une règle a retenue. Un responsable peut approuver cette version ou la rejeter pour qu’elle reste sur le Mac de l’expéditeur.",
               "Öppna Diff för att se exakt vilken ändring en regel höll kvar. Ägare kan godkänna den versionen eller avvisa den så att den stannar på avsändarens Mac.")
        case .incidents:
            tr("Investigate changes the workspace refused. Check the file, the sender and the reason, then use Audit Logs to see the full decision record.",
               "Examine les modifications refusées par l’espace. Vérifie le fichier, l’expéditeur et le motif, puis ouvre le journal d’audit pour voir le détail de la décision.",
               "Undersök ändringar som arbetsytan nekade. Kontrollera filen, avsändaren och orsaken och öppna sedan granskningsloggen för att se hela beslutsposten.")
        case .gateway:
            tr("Check whether the separately deployed LLM Gateway responds and what policy revision it reports. This service checks AI requests sent through it before forwarding them to a model provider.",
               "Vérifie si la passerelle LLM, déployée séparément, répond et quelle révision de politique elle indique. Elle contrôle les requêtes IA qui lui sont adressées avant de les transmettre à un fournisseur de modèles.",
               "Kontrollera om den separat installerade LLM-gatewayen svarar och vilken policyrevision den rapporterar. Den kontrollerar AI-förfrågningar som skickas genom den innan de vidarebefordras till en modellleverantör.")
        case .dataAccess:
            tr("Browse the shared folder and spot files flagged as protected or able to run code. Check which devices can reach the workspace host.",
               "Parcours le dossier partagé et repère les fichiers protégés ou capables d’exécuter du code. Vérifie quels appareils peuvent joindre l’hôte de l’espace.",
               "Bläddra i den delade mappen och hitta filer som är skyddade eller kan köra kod. Se vilka enheter som kan nå arbetsytans värd.")
        case .topology:
            tr("Follow requests from member devices to the publication gate, database or shared storage. Check device connectivity and storage usage from the host snapshot.",
               "Suis les requêtes des appareils vers le contrôle de publication, la base de données ou le stockage partagé. Consulte la connectivité et l’utilisation du stockage dans le relevé de l’hôte.",
               "Följ förfrågningar från medlemsenheter till publiceringsgrinden, databasen eller den delade lagringen. Se enheternas anslutning och lagringsanvändning i värdens ögonblicksbild.")
        case .activity:
            tr("Check uploads and downloads on this Mac, the current transfer mode and changes still waiting locally. Use Approvals for changes the host has held for review.",
               "Consulte les envois et réceptions de ce Mac, le mode de transfert et les modifications encore en attente en local. Ouvre Approbations pour celles que l’hôte a retenues pour examen.",
               "Se uppladdningar och nedladdningar på den här Macen, aktuellt överföringsläge och ändringar som fortfarande väntar lokalt. Öppna Godkännanden för ändringar som värden höll kvar för granskning.")
        case .audit:
            tr("Search the host’s decision history by file, member or rule. Select a row to see why it was allowed, held or blocked, and any recorded approval.",
               "Recherche dans les décisions de l’hôte par fichier, membre ou règle. Sélectionne une ligne pour voir pourquoi la modification a été autorisée, retenue ou bloquée et si une approbation a été enregistrée.",
               "Sök i värdens beslut efter fil, medlem eller regel. Välj en rad för att se varför ändringen tilläts, hölls kvar eller blockerades och om ett godkännande registrerades.")
        case .analytics:
            tr("See counts of allowed, held and blocked changes, plus request timings. These figures cover the records the host currently returns.",
               "Consulte le nombre de modifications autorisées, retenues et bloquées, ainsi que la durée des requêtes. Les chiffres couvrent les données que l’hôte renvoie actuellement.",
               "Se antalet tillåtna, kvarhållna och blockerade ändringar samt svarstider. Siffrorna täcker de poster som värden för närvarande returnerar.")
        case .orgSettings:
            tr("Check the workspace’s publication settings. On a live workspace, owners can configure the risk detector and stop or restore publication for everyone.",
               "Consulte les réglages de publication de l’espace. Dans un espace connecté, les responsables peuvent configurer le détecteur de risque, arrêter la publication pour tous ou la rétablir.",
               "Se arbetsytans publiceringsinställningar. I en ansluten arbetsyta kan ägare konfigurera riskdetektorn och stoppa eller återuppta publicering för alla.")
        case .integrations:
            tr("Check which services are connected to INVARIANT, including the decision service, risk detector and LLM Gateway. Open a service to see its current status or setup requirements.",
               "Vérifie quels services sont connectés à INVARIANT, dont le service de décision, le détecteur de risque et la passerelle LLM. Ouvre un service pour voir son état ou ses prérequis.",
               "Se vilka tjänster som är anslutna till INVARIANT, till exempel beslutstjänsten, riskdetektorn och LLM-gatewayen. Öppna en tjänst för att se status eller installationskrav.")
        case .account:
            tr("Check the name, device and role the workspace associates with this Mac. Change the app’s language or appearance here.",
               "Vérifie le nom, l’appareil et le rôle que l’espace associe à ce Mac. Change ici la langue ou l’apparence de l’application.",
               "Se vilket namn, vilken enhet och vilken roll arbetsytan kopplar till den här Macen. Ändra appens språk eller utseende här.")
        }
    }
}
