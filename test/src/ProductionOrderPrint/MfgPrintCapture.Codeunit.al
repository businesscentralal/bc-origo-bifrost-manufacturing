namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Foundation.Reporting;
using Origo.Bifrost.Manufacturing;
using System.Text;
using System.Utilities;

/// <summary>Issue 27: observes one print call: the dataset it was checked on, the layout Business Central rendered and the PDF before it is staged or encoded.</summary>
codeunit 97609 "Mfg Print Capture ori"
{
    EventSubscriberInstance = Manual;

    var
        CapturedPdf: Codeunit "Temp Blob";
        DatasetText: Text;
        PayloadText: Text;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod Order Print Render ori", 'OnAfterReadDataset', '', false, false)]
    local procedure CaptureDataset(Dataset: XmlDocument)
    begin
        Dataset.WriteTo(DatasetText);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod Order Print Impl ori", 'OnBeforeOutputPdf', '', false, false)]
    local procedure CapturePdf(Pdf: Codeunit "Temp Blob")
    var
        Source: InStream;
        Target: OutStream;
    begin
        Clear(CapturedPdf);
        Pdf.CreateInStream(Source);
        CapturedPdf.CreateOutStream(Target);
        CopyStream(Target, Source);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::ReportManagement, 'OnAfterDocumentReady', '', false, false)]
    local procedure CapturePayload(ObjectId: Integer; ObjectPayload: JsonObject; DocumentStream: InStream; var TargetStream: OutStream; var Success: Boolean)
    begin
        ObjectPayload.WriteTo(PayloadText);
    end;

    /// <summary>Forgets earlier captures.</summary>
    procedure Reset()
    begin
        Clear(CapturedPdf);
        DatasetText := '';
        PayloadText := '';
    end;

    /// <summary>Returns the dataset as XML text.</summary>
    procedure GetDataset(): Text
    begin
        exit(DatasetText);
    end;

    /// <summary>Returns the report payload of the rendered document.</summary>
    procedure GetPayload(): Text
    begin
        exit(PayloadText);
    end;

    /// <summary>Returns the size of the captured PDF.</summary>
    procedure PdfLength(): Integer
    begin
        exit(CapturedPdf.Length());
    end;

    /// <summary>Returns the captured PDF as base64.</summary>
    procedure PdfBase64(): Text
    begin
        exit(ToBase64(CapturedPdf));
    end;

    /// <summary>Returns any blob as base64, to compare every byte.</summary>
    procedure ToBase64(Blob: Codeunit "Temp Blob"): Text
    var
        Base64Convert: Codeunit "Base64 Convert";
        Source: InStream;
    begin
        Blob.CreateInStream(Source);
        exit(Base64Convert.ToBase64(Source));
    end;
}
