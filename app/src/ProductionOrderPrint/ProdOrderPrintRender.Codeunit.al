namespace Origo.Bifrost.Manufacturing;

using Microsoft.Foundation.Reporting;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Reports;
using System.Reflection;
using System.Utilities;

/// <summary>
/// Renders one shop-floor document of a production order for Manufacturing.ProductionOrder.Print and always rolls the
/// database back. The report first gives its dataset; the PDF is made only when the dataset has something to print.
/// Every Commit made while the report runs is ignored and the run ends with a deliberate error, so no change is kept.
/// </summary>
codeunit 10077458 "Prod Order Print Render ori"
{
    Access = Internal;
    Permissions = tabledata "Production Order" = R;

    var
        ReportSelections: Record "Report Selections";
        PdfBlob: Codeunit "Temp Blob";
        OrderStatus: Enum "Production Order Status";
        OrderNo: Code[20];
        StartsFromComponents: Boolean;
        Outcome: Enum "Prod Order Print Outcome ori";
        RollbackTok: Label 'The print run is always rolled back.', Locked = true;

    trigger OnRun()
    begin
        Outcome := Render();
        Error(RollbackTok);
    end;

    /// <summary>Sets what the next Run renders.</summary>
    /// <param name="NewReportSelections">The report and, when the line names one, its layout.</param>
    /// <param name="ProductionOrder">The production order to print.</param>
    /// <param name="NewStartsFromComponents">True for the picking list, whose report has components but no production order.</param>
    internal procedure Setup(NewReportSelections: Record "Report Selections"; ProductionOrder: Record "Production Order"; NewStartsFromComponents: Boolean)
    begin
        StartsFromComponents := NewStartsFromComponents;
        ReportSelections := NewReportSelections;
        OrderStatus := ProductionOrder.Status;
        OrderNo := ProductionOrder."No.";
        Outcome := Outcome::Failed;
        Clear(PdfBlob);
    end;

    /// <summary>Returns how the last run ended.</summary>
    /// <returns>The outcome; Failed when Business Central raised an error.</returns>
    internal procedure GetOutcome(): Enum "Prod Order Print Outcome ori"
    begin
        exit(Outcome);
    end;

    /// <summary>Returns the rendered PDF.</summary>
    /// <param name="Pdf">Receives the PDF.</param>
    internal procedure GetPdf(var Pdf: Codeunit "Temp Blob")
    begin
        Pdf := PdfBlob;
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    local procedure Render(): Enum "Prod Order Print Outcome ori"
    var
        Layout: Codeunit "Prod Order Print Layout ori";
        FilteredRecord: RecordRef;
        PdfStream: OutStream;
    begin
        FilterRecord(FilteredRecord);
        if not HasDataItem(FilteredRecord.Number()) then
            exit(Outcome::NoOrderDataItem);
        if not HasRowsToPrint(FilteredRecord) then
            exit(Outcome::NothingToPrint);
        if not Layout.Prepare(ReportSelections) then
            exit(Outcome::NoPdfLayout);
        PdfBlob.CreateOutStream(PdfStream);
        Report.SaveAs(ReportSelections."Report ID", '', ReportFormat::Pdf, PdfStream, FilteredRecord);
        if not PdfBlob.HasValue() then
            exit(Outcome::NothingToPrint);
        exit(Outcome::Printed);
    end;

    /// <summary>The picking list starts from items, so only a filter on the components keeps other orders out of it.</summary>
    local procedure FilterRecord(var FilteredRecord: RecordRef)
    var
        ProductionOrder: Record "Production Order";
        ProdOrderComponent: Record "Prod. Order Component";
    begin
        if StartsFromComponents then begin
            ProdOrderComponent.SetRange(Status, OrderStatus);
            ProdOrderComponent.SetRange("Prod. Order No.", OrderNo);
            FilteredRecord.GetTable(ProdOrderComponent);
            exit;
        end;
        ProductionOrder.SetRange(Status, OrderStatus);
        ProductionOrder.SetRange("No.", OrderNo);
        FilteredRecord.GetTable(ProductionOrder);
    end;

    local procedure HasDataItem(TableNo: Integer): Boolean
    var
        ReportDataItems: Record "Report Data Items";
    begin
        ReportDataItems.SetRange("Report ID", ReportSelections."Report ID");
        ReportDataItems.SetRange("Related Table ID", TableNo);
        exit(not ReportDataItems.IsEmpty());
    end;

    local procedure HasRowsToPrint(FilteredRecord: RecordRef): Boolean
    var
        DatasetBlob: Codeunit "Temp Blob";
        DatasetStream: OutStream;
        ReadStream: InStream;
        Dataset: XmlDocument;
        Rows: XmlNodeList;
    begin
        DatasetBlob.CreateOutStream(DatasetStream, TextEncoding::UTF8);
        Report.SaveAs(ReportSelections."Report ID", '', ReportFormat::Xml, DatasetStream, FilteredRecord);
        if not DatasetBlob.HasValue() then
            exit(false);
        DatasetBlob.CreateInStream(ReadStream, TextEncoding::UTF8);
        XmlDocument.ReadFrom(ReadStream, Dataset);
        OnAfterReadDataset(Dataset);
        if not Dataset.SelectNodes(RowPath(), Rows) then
            exit(false);
        exit(Rows.Count() > 0);
    end;

    /// <summary>A standard report has something to print when it kept a routing line or component; another report when its dataset has a row.</summary>
    local procedure RowPath(): Text
    var
        ColumnPathTok: Label '//Column[@name="%1"]', Locked = true;
    begin
        case ReportSelections."Report ID" of
            Report::"Prod. Order - Job Card":
                exit(StrSubstNo(ColumnPathTok, 'OPNo_ProdOrderRtngLine'));
            Report::"Prod. Order - Mat. Requisition",
            Report::"Prod. Order - Shortage List":
                exit(StrSubstNo(ColumnPathTok, 'ItemNo_ProdOrderComp'));
            Report::"Prod. Order - Picking List":
                exit(StrSubstNo(ColumnPathTok, 'ProdOrdNo_ProdOrderComp'));
        end;
        // An empty report still writes its data item, but without columns.
        exit('//Column');
    end;

    /// <summary>Raised once per run with the dataset the print is checked on; subscribers must not change it.</summary>
    /// <param name="Dataset">The dataset of the report.</param>
    [InternalEvent(false)]
    local procedure OnAfterReadDataset(Dataset: XmlDocument)
    begin
    end;
}
