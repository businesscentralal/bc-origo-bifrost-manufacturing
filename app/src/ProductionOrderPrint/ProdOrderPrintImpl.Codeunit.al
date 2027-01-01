namespace Origo.Bifrost.Manufacturing;

using Microsoft.Foundation.Reporting;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Reports;
using Origo.Bifrost;
using System.Reflection;
using System.Text;
using System.Utilities;

/// <summary>
/// Executes Manufacturing.ProductionOrder.Print: gives the job card, material requisition, shortage list or picking list
/// of one production order as PDF. The render is rolled back; a new staged file is the only thing that can be saved.
/// </summary>
codeunit 10077455 "Prod Order Print Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    Permissions =
        tabledata "Production Order" = R,
        tabledata "Report Selections" = R;

    var
        Contract: Codeunit "Prod Order Print Contract ori";
        MessageTypeTok: Label 'Manufacturing.ProductionOrder.Print', Locked = true;
        PdfContentTypeTok: Label 'application/pdf', Locked = true;

    /// <summary>Requires the Manufacturing read token even when native roles grant broad execution.</summary>
    /// <returns>True when the caller has the Manufacturing read role.</returns>
    procedure IsEnabled(): Boolean
    var
        Gate: Record "Mfg Write Gate ori";
    begin
        exit(Gate.ReadPermission());
    end;

    /// <summary>Identifies the production order table for discovery.</summary>
    /// <returns>The production order table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Production Order");
    end;

    /// <summary>Declares an outbound operation.</summary>
    /// <returns>Outbound.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    /// <summary>Returns localized catalogue text.</summary>
    /// <returns>The description of the type.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Prints the job card, material requisition, shortage list or picking list of a production order as PDF.', Comment = 'is-IS=Prentar verkspjald, efniskaupatillögu, vöntunarlista eða tínslulista framleiðslupöntunar sem PDF.';
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns localized catalogue keywords.</summary>
    /// <returns>Comma-separated keywords.</returns>
    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'print production order, pdf, job card, material requisition, shortage list, picking list, shop floor documents', Comment = 'is-IS=prenta framleiðslupöntun, pdf, verkspjald, efniskaupatillaga, vöntunarlisti, tínslulisti, skjöl fyrir framleiðslugólf';
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Returns localized selection text.</summary>
    /// <returns>The selection description.</returns>
    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Read-only. Gives one document of a production order as PDF, as base64 or as a staged file. Nothing else is saved.', Comment = 'is-IS=Eingöngu lestur. Skilar einu skjali framleiðslupöntunar sem PDF, sem base64 eða sem biðskrá (staged). Ekkert annað er vistað.';
    begin
        exit(SelectionLbl);
    end;

    /// <summary>Returns the envelope chapter.</summary>
    /// <param name="Envelope">Receives the envelope.</param>
    /// <returns>True.</returns>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        Contract.GetEnvelope(Envelope);
        exit(true);
    end;

    /// <summary>Returns the target chapter.</summary>
    /// <param name="Target">Receives the target entries.</param>
    /// <returns>True.</returns>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        Contract.GetTarget(Target);
        exit(true);
    end;

    /// <summary>Returns the parameters chapter.</summary>
    /// <param name="Parameters">Receives the parameters.</param>
    /// <returns>True.</returns>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Contract.GetParameters(Parameters);
        exit(true);
    end;

    /// <summary>Returns the response chapter.</summary>
    /// <param name="Response">Receives the response fields.</param>
    /// <returns>True.</returns>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Contract.GetResponse(Response);
        exit(true);
    end;

    /// <summary>Returns the errors chapter.</summary>
    /// <param name="Errors">Receives the errors.</param>
    /// <returns>True.</returns>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Contract.GetErrors(Errors);
        exit(true);
    end;

    /// <summary>Returns the effect chapter.</summary>
    /// <param name="Effect">Receives the effect.</param>
    /// <returns>True.</returns>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Contract.GetEffect(Effect);
        exit(true);
    end;

    /// <summary>Returns the related chapter.</summary>
    /// <param name="Related">Receives the related types.</param>
    /// <returns>True.</returns>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Contract.GetRelated(Related);
        exit(true);
    end;

    /// <summary>Returns the workflow chapter.</summary>
    /// <param name="Workflow">Receives the workflow.</param>
    /// <returns>True.</returns>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Contract.GetWorkflow(Workflow);
        exit(true);
    end;

    /// <summary>Returns the examples chapter.</summary>
    /// <param name="Examples">Receives the examples.</param>
    /// <returns>True.</returns>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Contract.GetExamples(Examples);
        exit(true);
    end;

    /// <summary>Returns the overview chapter.</summary>
    /// <param name="Overview">Receives the overview.</param>
    /// <returns>True.</returns>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Contract.GetOverview(Overview);
        exit(true);
    end;

    /// <summary>Returns the notes chapter.</summary>
    /// <param name="Notes">Receives the notes.</param>
    /// <returns>True.</returns>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Contract.GetNotes(Notes);
        exit(true);
    end;

    /// <summary>Declares no app-specific metering in addition to Foundation.</summary>
    /// <param name="Metering">Stays empty.</param>
    /// <returns>False.</returns>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Validates the request, prints the document and answers with the PDF.</summary>
    /// <param name="Argument">The request and response message.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        ProductionOrder: Record "Production Order";
        ReportSelections: Record "Report Selections";
        Request: Codeunit "Prod Order Print Request ori";
        Pdf: Codeunit "Temp Blob";
        RoleLbl: Label 'The Manufacturing read role is required.', Comment = 'is-IS=Leshlutverk framleiðslu er áskilið.';
        ReadLbl: Label 'You do not have permission to read production orders and report selections in Business Central.', Comment = 'is-IS=Þú hefur ekki heimild til að lesa framleiðslupantanir og skýrsluval í Business Central.';
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not Request.Read(Argument) then
            exit;
        if not IsEnabled() then begin
            Deny(Argument, RoleLbl);
            exit;
        end;
        if not (ProductionOrder.ReadPermission() and ReportSelections.ReadPermission()) then begin
            Deny(Argument, ReadLbl);
            exit;
        end;
        if not Request.FindOrder(Argument, ProductionOrder) then
            exit;
        if not FindReport(Argument, Request.GetDocument(), ReportSelections) then
            exit;
        if not Print(Argument, Request, ProductionOrder, ReportSelections, Pdf) then
            exit;
        WriteResponse(Argument, Request, ProductionOrder, ReportSelections."Report ID", Pdf);
    end;

    /// <summary>Uses the first line of the report selection that names a report; the picking list has no selection in Business Central.</summary>
    local procedure FindReport(var Argument: Record "Message Argument ori"; DocumentName: Text; var ReportSelections: Record "Report Selections"): Boolean
    var
        NoReportLbl: Label 'No report is selected for %1.', Comment = '%1 = document, is-IS=Engin skýrsla er valin fyrir %1.';
        NoReportNextLbl: Label 'Choose a report for this document on the page Report Selection - Production in Business Central, then send the request again.', Comment = 'is-IS=Veldu skýrslu fyrir þetta skjal á síðunni Skýrsluval – Framleiðsla í Business Central og sendu beiðnina aftur.';
    begin
        case DocumentName of
            'jobCard':
                ReportSelections.SetRange(Usage, ReportSelections.Usage::M1);
            'materialRequisition':
                ReportSelections.SetRange(Usage, ReportSelections.Usage::M2);
            'shortageList':
                ReportSelections.SetRange(Usage, ReportSelections.Usage::M3);
            else begin
                ReportSelections."Report ID" := Report::"Prod. Order - Picking List";
                exit(true);
            end;
        end;
        ReportSelections.SetFilter("Report ID", '<>0');
        ReportSelections.SetLoadFields("Report ID", "Report Layout Name", "Report Layout AppID", "Custom Report Layout Code");
        if ReportSelections.FindFirst() then
            exit(true);
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoReportLbl, DocumentName), 'document', DocumentName, '', NoReportNextLbl);
        exit(false);
    end;

    local procedure Print(var Argument: Record "Message Argument ori"; Request: Codeunit "Prod Order Print Request ori"; ProductionOrder: Record "Production Order"; ReportSelections: Record "Report Selections"; var Pdf: Codeunit "Temp Blob"): Boolean
    var
        Render: Codeunit "Prod Order Print Render ori";
        Layout: Codeunit "Prod Order Print Layout ori";
        OriginalLanguage: Integer;
        ErrorText: Text;
        ErrorCode: Text;
    begin
        Render.Setup(ReportSelections, ProductionOrder, Request.GetDocument() = 'pickingList');
        OriginalLanguage := GlobalLanguage();
        if Request.GetLanguageId() <> 0 then
            GlobalLanguage(Request.GetLanguageId());
        if Render.Run() then;
        ErrorText := GetLastErrorText();
        ErrorCode := GetLastErrorCode();
        GlobalLanguage(OriginalLanguage);
        Layout.Reset();
        if Render.GetOutcome() = "Prod Order Print Outcome ori"::Printed then begin
            Render.GetPdf(Pdf);
            exit(true);
        end;
        RefusePrint(Argument, Render.GetOutcome(), Request.GetDocument(), ProductionOrder."No.", ReportSelections."Report ID", ErrorText, ErrorCode);
        exit(false);
    end;

    local procedure RefusePrint(var Argument: Record "Message Argument ori"; Outcome: Enum "Prod Order Print Outcome ori"; DocumentName: Text; OrderNo: Code[20]; ReportId: Integer; ErrorText: Text; ErrorCode: Text)
    var
        MessageText: Text;
        NextStep: Text;
        DeniedLbl: Label 'You do not have permission to print this document: %1', Comment = '%1 = Business Central error text, is-IS=Þú hefur ekki heimild til að prenta þetta skjal: %1';
        FailedLbl: Label 'The report %1 could not be printed: %2', Comment = '%1 = report ID, %2 = Business Central error text, is-IS=Ekki tókst að prenta skýrsluna %1: %2';
        FailedNextLbl: Label 'Correct the cause named in the text, or choose another report on the page Report Selection - Production, then send the request again.', Comment = 'is-IS=Lagfærðu orsökina sem textinn nefnir, eða veldu aðra skýrslu á síðunni Skýrsluval – Framleiðsla, og sendu beiðnina aftur.';
        NoOrderLbl: Label 'The report %1 is not built on production orders, so it cannot be limited to one order.', Comment = '%1 = report ID, is-IS=Skýrslan %1 byggir ekki á framleiðslupöntunum og því er ekki hægt að afmarka hana við eina pöntun.';
        NoOrderNextLbl: Label 'Choose a report that starts from production orders on the page Report Selection - Production, then send the request again.', Comment = 'is-IS=Veldu skýrslu sem byggir á framleiðslupöntunum á síðunni Skýrsluval – Framleiðsla og sendu beiðnina aftur.';
        NoLayoutLbl: Label 'The report %1 has no layout that can be saved as PDF.', Comment = '%1 = report ID, is-IS=Skýrslan %1 hefur ekkert útlit sem hægt er að vista sem PDF.';
        NoLayoutNextLbl: Label 'Add a Word or RDLC layout to the report on the page Report Layouts, or choose another report, then send the request again.', Comment = 'is-IS=Bættu Word- eða RDLC-útliti við skýrsluna á síðunni Skýrsluútlit, eða veldu aðra skýrslu, og sendu beiðnina aftur.';
    begin
        case Outcome of
            Outcome::NoOrderDataItem:
                begin
                    MessageText := StrSubstNo(NoOrderLbl, ReportId);
                    NextStep := NoOrderNextLbl;
                end;
            Outcome::NoPdfLayout:
                begin
                    MessageText := StrSubstNo(NoLayoutLbl, ReportId);
                    NextStep := NoLayoutNextLbl;
                end;
            Outcome::NothingToPrint:
                GetNothingToPrint(ReportId, OrderNo, MessageText, NextStep);
            else begin
                if IsPermissionError(ErrorCode) then begin
                    Deny(Argument, StrSubstNo(DeniedLbl, ErrorText));
                    exit;
                end;
                MessageText := StrSubstNo(FailedLbl, ReportId, ErrorText);
                NextStep := FailedNextLbl;
            end;
        end;
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, MessageText, 'document', DocumentName, '', NextStep);
    end;

    local procedure GetNothingToPrint(ReportId: Integer; OrderNo: Code[20]; var MessageText: Text; var NextStep: Text)
    var
        NoRoutingLbl: Label 'Production order %1 has no routing lines, so there is no job card to print.', Comment = '%1 = order number, is-IS=Framleiðslupöntun %1 hefur engar leiðarlínur og því er ekkert verkspjald til að prenta.';
        NoRoutingNextLbl: Label 'Add routing lines to the production order in Business Central, or print another document.', Comment = 'is-IS=Bættu leiðarlínum við framleiðslupöntunina í Business Central, eða prentaðu annað skjal.';
        NoMaterialLbl: Label 'Production order %1 has no components left to requisition.', Comment = '%1 = order number, is-IS=Framleiðslupöntun %1 hefur enga íhluti sem á eftir að biðja um.';
        NoShortageLbl: Label 'Production order %1 has no component shortage, so there is no shortage list to print.', Comment = '%1 = order number, is-IS=Enga íhluti skortir í framleiðslupöntun %1 og því er enginn vöntunarlisti til að prenta.';
        NoShortageNextLbl: Label 'Nothing needs to be printed. Read the component figures with Manufacturing.ComponentAvailability.Get.', Comment = 'is-IS=Ekkert þarf að prenta. Lestu tölur um íhluti með Manufacturing.ComponentAvailability.Get.';
        NoPickLbl: Label 'Production order %1 has no components left to pick.', Comment = '%1 = order number, is-IS=Framleiðslupöntun %1 hefur enga íhluti sem á eftir að tína.';
        ComponentsNextLbl: Label 'Check the status and the remaining quantity of the components of the production order, or print another document.', Comment = 'is-IS=Athugaðu stöðu framleiðslupöntunarinnar og eftirstöðvar íhluta hennar, eða prentaðu annað skjal.';
        NoRowsLbl: Label 'The report %1 has nothing to print for production order %2.', Comment = '%1 = report ID, %2 = order number, is-IS=Skýrslan %1 hefur ekkert til að prenta fyrir framleiðslupöntun %2.';
        NoRowsNextLbl: Label 'Check the lines of the production order, or choose another report on the page Report Selection - Production.', Comment = 'is-IS=Athugaðu línur framleiðslupöntunarinnar, eða veldu aðra skýrslu á síðunni Skýrsluval – Framleiðsla.';
    begin
        case ReportId of
            Report::"Prod. Order - Job Card":
                begin
                    MessageText := StrSubstNo(NoRoutingLbl, OrderNo);
                    NextStep := NoRoutingNextLbl;
                end;
            Report::"Prod. Order - Mat. Requisition":
                begin
                    MessageText := StrSubstNo(NoMaterialLbl, OrderNo);
                    NextStep := ComponentsNextLbl;
                end;
            Report::"Prod. Order - Shortage List":
                begin
                    MessageText := StrSubstNo(NoShortageLbl, OrderNo);
                    NextStep := NoShortageNextLbl;
                end;
            Report::"Prod. Order - Picking List":
                begin
                    MessageText := StrSubstNo(NoPickLbl, OrderNo);
                    NextStep := ComponentsNextLbl;
                end;
            else begin
                MessageText := StrSubstNo(NoRowsLbl, ReportId, OrderNo);
                NextStep := NoRowsNextLbl;
            end;
        end;
    end;

    local procedure Deny(var Argument: Record "Message Argument ori"; MessageText: Text)
    var
        DeniedNextLbl: Label 'Ask an administrator for one of the permission sets BIFROST Read ori, BIFROST Full ori or BIFROST Mfg ori, and for a Business Central role that can read production orders and run the report.', Comment = 'is-IS=Biddu kerfisstjóra um eina af heimildasamstæðunum BIFROST Read ori, BIFROST Full ori eða BIFROST Mfg ori og um Business Central hlutverk sem má lesa framleiðslupantanir og keyra skýrsluna.';
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, MessageText, '', '', '', DeniedNextLbl);
    end;

    /// <summary>Business Central's codes for a missing right are DB:ClientReadDenied, DB:ClientExecuteDenied and the like.</summary>
    local procedure IsPermissionError(ErrorCode: Text): Boolean
    begin
        exit(ErrorCode.StartsWith('DB:Client') and ErrorCode.EndsWith('Denied'));
    end;

    local procedure WriteResponse(var Argument: Record "Message Argument ori"; Request: Codeunit "Prod Order Print Request ori"; ProductionOrder: Record "Production Order"; ReportId: Integer; Pdf: Codeunit "Temp Blob")
    var
        AllObjWithCaption: Record AllObjWithCaption;
        BlobStaging: Codeunit "Blob Staging ori";
        Base64Convert: Codeunit "Base64 Convert";
        Lookup: Codeunit "Mfg Prod Order Lookup ori";
        PdfStream: InStream;
        Result: JsonObject;
        FileName: Text;
        StagingId: Guid;
    begin
        AllObjWithCaption.SetLoadFields("Object Caption");
        if AllObjWithCaption.Get(AllObjWithCaption."Object Type"::Report, ReportId) then;
        FileName := Request.GetDocument() + '-' + ConvertStr(ProductionOrder."No.", '\/:*?"<>|', '_________') + '.pdf';
        OnBeforeOutputPdf(Pdf);
        Pdf.CreateInStream(PdfStream);
        Result.Add('status', 'Success');
        Result.Add('document', Request.GetDocument());
        Result.Add('documentNo', ProductionOrder."No.");
        Result.Add('orderStatus', Lookup.StatusName(ProductionOrder.Status));
        Result.Add('reportId', ReportId);
        Result.Add('reportName', AllObjWithCaption."Object Caption");
        Result.Add('fileName', FileName);
        Result.Add('mimeType', PdfContentTypeTok);
        Result.Add('sizeBytes', Pdf.Length());
        if Request.IsStaged() then begin
            StagingId := BlobStaging.Create(PdfStream, FileName, PdfContentTypeTok, MessageTypeTok);
            Result.Add('staged', true);
            Result.Add('stagingId', LowerCase(Format(StagingId, 0, 4)));
            Result.Add('contentType', PdfContentTypeTok);
            Result.Add('byteSize', Pdf.Length());
        end else
            Result.Add('contentBase64', Base64Convert.ToBase64(PdfStream));
        Argument.SetResponseJson(Result);
        Argument."Content Type" := Argument.GetContentTypeJson();
    end;

    /// <summary>Raised once per PDF, before it is staged or encoded; subscribers must not change the PDF.</summary>
    /// <param name="Pdf">The PDF of this call.</param>
    [InternalEvent(false)]
    local procedure OnBeforeOutputPdf(Pdf: Codeunit "Temp Blob")
    begin
    end;
}
