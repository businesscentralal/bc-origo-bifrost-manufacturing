namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.Setup;
using Origo.Bifrost;

/// <summary>
/// Reports the setup state of Bifrost Manufacturing to Foundation's Help.Apps.Get (core#1748).
/// Bifrost Manufacturing has no setup table of its own: its message types need the Business Central
/// Manufacturing Setup, with a number series for each production order status and the unit that
/// capacity is shown in. The subscriber answers only for this app's own id, reads that one record with
/// SetLoadFields and never writes. Without read permission on Manufacturing Setup it does not answer,
/// so Foundation keeps its Assisted Setup answer.
/// </summary>
codeunit 10077117 "Mfg App Status ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        SetupStepTok: Label 'MFGSETUP', Locked = true;
        OrderNosStepTok: Label 'ORDERNOS', Locked = true;
        CapacityStepTok: Label 'CAPACITY', Locked = true;
        ReadTypeTok: Label 'Manufacturing.ComponentAvailability.Get', Locked = true;
        SetupStepLbl: Label 'Manufacturing Setup', Comment = 'is-IS=Framleiðslugrunnur';
        OrderNosStepLbl: Label 'Production order number series', Comment = 'is-IS=Númeraraðir framleiðslupantana';
        CapacityStepLbl: Label 'Capacity unit of measure', Comment = 'is-IS=Mælieining afkastagetu';
        SetupTextLbl: Label 'Open Manufacturing Setup and fill in the manufacturing defaults.', Comment = 'is-IS=Opnaðu framleiðslugrunn og fylltu út sjálfgildi framleiðslu.';
        OrderNosTextLbl: Label 'In Manufacturing Setup, choose a number series for planned, firm planned and released production orders.', Comment = 'is-IS=Veldu í framleiðslugrunni númeraröð fyrir áætlaðar, fastáætlaðar og útgefnar framleiðslupantanir.';
        CapacityTextLbl: Label 'In Manufacturing Setup, choose the unit of measure in Show Capacity In.', Comment = 'is-IS=Veldu í framleiðslugrunni mælieininguna í Sýna afkastagetu í.';
        ReadyNextLbl: Label 'Setup is complete. Check component availability for a production order with Manufacturing.ComponentAvailability.Get.', Comment = 'is-IS=Uppsetningu er lokið. Athugaðu framboð íhluta fyrir framleiðslupöntun með Manufacturing.ComponentAvailability.Get.';
        NoOwnSetupNoteLbl: Label 'Bifrost Manufacturing has no setup page of its own. It uses the Business Central Manufacturing Setup.', Comment = 'is-IS=Bifröst - framleiðsla hefur enga eigin uppsetningarsíðu. Hún notar framleiðslugrunn Business Central.';
        PermissionNoteLbl: Label 'Assign the Bifrost Manufacturing permission set to the users and services that call these message types.', Comment = 'is-IS=Úthlutaðu heimildasamstæðunni Bifröst - framleiðsla til notenda og þjónustna sem kalla á þessar skeytagerðir.';

    /// <summary>
    /// Answers Help.Apps.Get for Bifrost Manufacturing only: ready when Manufacturing Setup exists with every
    /// production order number series and a capacity unit of measure.
    /// </summary>
    /// <param name="AppId">The installed app Foundation asks about.</param>
    /// <param name="Detail">True for the app detail (steps and notes), false for the overview.</param>
    /// <param name="AppStatus">The fresh status builder for this app.</param>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Help Apps Events ori", OnGetAppStatus, '', false, false)]
    local procedure GetAppStatus(AppId: Guid; Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        Info: ModuleInfo;
        HasSetup: Boolean;
        HasOrderNos: Boolean;
        HasCapacity: Boolean;
    begin
        NavApp.GetCurrentModuleInfo(Info);
        if AppId <> Info.Id() then
            exit;
        if not ManufacturingSetup.ReadPermission() then
            exit;

        ManufacturingSetup.SetLoadFields("Planned Order Nos.", "Firm Planned Order Nos.", "Released Order Nos.", "Show Capacity In");
        HasSetup := ManufacturingSetup.Get();
        HasOrderNos := HasSetup and
            (ManufacturingSetup."Planned Order Nos." <> '') and (ManufacturingSetup."Firm Planned Order Nos." <> '') and
            (ManufacturingSetup."Released Order Nos." <> '');
        HasCapacity := HasSetup and (ManufacturingSetup."Show Capacity In" <> '');

        AppStatus.SetReady(HasSetup and HasOrderNos and HasCapacity);
        case true of
            not HasSetup:
                AppStatus.SetNextStep(SetupTextLbl, '', Page::"Manufacturing Setup");
            not HasOrderNos:
                AppStatus.SetNextStep(OrderNosTextLbl, '', Page::"Manufacturing Setup");
            not HasCapacity:
                AppStatus.SetNextStep(CapacityTextLbl, '', Page::"Manufacturing Setup");
            else
                AppStatus.SetNextStep(ReadyNextLbl, ReadTypeTok, 0);
        end;
        if not Detail then
            exit;

        AppStatus.AddStep(SetupStepTok, SetupStepLbl, HasSetup);
        AppStatus.SetStepAction(SetupStepTok, '', Page::"Manufacturing Setup", SetupTextLbl);
        AppStatus.AddStep(OrderNosStepTok, OrderNosStepLbl, HasOrderNos);
        AppStatus.SetStepAction(OrderNosStepTok, '', Page::"Manufacturing Setup", OrderNosTextLbl);
        AppStatus.AddStep(CapacityStepTok, CapacityStepLbl, HasCapacity);
        AppStatus.SetStepAction(CapacityStepTok, '', Page::"Manufacturing Setup", CapacityTextLbl);
        AppStatus.AddNote(NoOwnSetupNoteLbl);
        AppStatus.AddNote(PermissionNoteLbl);
    end;
}
