namespace Origo.Bifrost.Manufacturing;

using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;

/// <summary>
/// Suppresses the commit Business Central performs when a production BOM version or a
/// routing version changes status, and only while <c>BOM Routing Context ori</c> is active.
/// Header status validation does not commit. Outside a Bifrost call the flag is clear, so a
/// page-style validate commits exactly as standard Business Central does.
/// A generic Data.Records.Set in setup mode is covered by <c>BOM Routing Restrict ori</c>, which is not bound manually.
/// </summary>
codeunit 10077092 "BOM Routing Events ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;
    InherentPermissions = X;
    InherentEntitlements = X;

    [EventSubscriber(ObjectType::Table, Database::"Production BOM Version", OnValidateStatusBeforeCommit, '', false, false)]
    local procedure SkipProdBomVersionCommit(var ProductionBOMVersion: Record "Production BOM Version"; var SkipCommit: Boolean)
    var
        Context: Codeunit "BOM Routing Context ori";
    begin
        if Context.IsActive() then
            SkipCommit := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Routing Version", OnValidateStatusBeforeCommit, '', false, false)]
    local procedure SkipRoutingVersionCommit(var RoutingVersion: Record "Routing Version"; var SkipCommit: Boolean)
    var
        Context: Codeunit "BOM Routing Context ori";
    begin
        if Context.IsActive() then
            SkipCommit := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"BOM Routing Context ori", OnIsActive, '', false, false)]
    local procedure MarkActive(var Active: Boolean)
    begin
        Active := true;
    end;
}
