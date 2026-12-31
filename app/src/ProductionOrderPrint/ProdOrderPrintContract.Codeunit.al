namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>English public help for Manufacturing.ProductionOrder.Print.</summary>
codeunit 10077459 "Prod Order Print Contract ori"
{
    Access = Internal;

    /// <summary>Declares a synchronous JSON read.</summary>
    /// <param name="Envelope">Receives the envelope.</param>
    internal procedure GetEnvelope(var Envelope: JsonObject)
    var
        Subject: JsonObject;
    begin
        Subject.Add('use', 'notUsed');
        Envelope.Add('subject', Subject);
        Envelope.Add('dataRequired', true);
        Envelope.Add('version', '1.0');
        Envelope.Add('contentType', 'text/json');
    end;

    /// <summary>Describes the production order identity.</summary>
    /// <param name="Target">Receives the target entries.</param>
    internal procedure GetTarget(var Target: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(Contract.TargetEntry('data.no', 'document no.', 'The order number; add status when the number exists with more than one status.'));
        Target.Add(Contract.TargetEntry('data.systemId', 'guid', 'The production order SystemId. Every supplied identifier must name the same order.'));
    end;

    /// <summary>Lists the accepted keys and their rules.</summary>
    /// <param name="Parameters">Receives the parameters.</param>
    internal procedure GetParameters(var Parameters: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('no', 'string', false, 'Production order number, at most 20 characters. Required unless systemId is sent; both may be sent when they name the same order.'));
        Parameters.Add(Contract.Parameter('systemId', 'string', false, 'Production order SystemId, a GUID. Required unless no is sent.'));
        Parameters.Add(Contract.Parameter('status', 'string', false, 'Simulated, Planned, FirmPlanned (or Firm Planned), Released or Finished, not case-sensitive. Needed only when the number exists with more than one status.'));
        Parameters.Add(Contract.Parameter('document', 'string', true, 'jobCard, materialRequisition, shortageList or pickingList, not case-sensitive.'));
        Parameters.Add(Contract.Parameter('languageCode', 'string', false, 'Code from the Languages page, for example ENU or ISL. The document is printed in this language. Default is the language of the call.'));
        Parameters.Add(Contract.Parameter('output', 'string', false, 'inline or staged, not case-sensitive. inline (default) returns the PDF in contentBase64. staged stores the PDF as a new staged file and returns stagingId, contentType and byteSize instead. Chain it with @N.stagingId.'));
    end;

    /// <summary>Documents the response fields.</summary>
    /// <param name="Response">Receives the response.</param>
    internal procedure GetResponse(var Response: JsonObject)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        Fields: JsonArray;
    begin
        Fields.Add(Contract.ResponseField('status', 'string', 'Success; refusals use the standard Error envelope.'));
        Fields.Add(Contract.ResponseField('document', 'string', 'jobCard, materialRequisition, shortageList or pickingList.'));
        Fields.Add(Contract.ResponseField('documentNo', 'string', 'Production order number.'));
        Fields.Add(Contract.ResponseField('orderStatus', 'string', 'Status of the order: Simulated, Planned, FirmPlanned, Released or Finished.'));
        Fields.Add(Contract.ResponseField('reportId', 'integer', 'The report that was printed.'));
        Fields.Add(Contract.ResponseField('reportName', 'string', 'The caption of that report, in the language of the call.'));
        Fields.Add(Contract.ResponseField('fileName', 'string', 'File name for the PDF, for example jobCard-101001.pdf.'));
        Fields.Add(Contract.ResponseField('mimeType', 'string', 'Always application/pdf.'));
        Fields.Add(Contract.ResponseField('sizeBytes', 'integer', 'Size of the PDF in bytes.'));
        Fields.Add(Contract.ResponseField('contentBase64', 'string', 'output inline only: the PDF, base64 encoded.'));
        Fields.Add(Contract.ResponseField('staged', 'boolean', 'output staged only: true.'));
        Fields.Add(Contract.ResponseField('stagingId', 'string', 'output staged only: the SystemId of the new staged file. The file is the PDF itself, not base64.'));
        Fields.Add(Contract.ResponseField('contentType', 'string', 'output staged only: application/pdf.'));
        Fields.Add(Contract.ResponseField('byteSize', 'integer', 'output staged only: size of the staged file in bytes.'));
        Response.Add('contentType', 'text/json');
        Response.Add('fields', Fields);
    end;

    /// <summary>Declares refusals with recovery guidance.</summary>
    /// <param name="Errors">Receives the errors.</param>
    internal procedure GetErrors(var Errors: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::MissingParameter, 'document is missing, blank or null, or neither no nor systemId was sent.', 'Send document and no or systemId.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, 'status, document, languageCode or output is a text outside the accepted values, or no is longer than 20 characters.', 'Use the values in the parameters chapter.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, 'A value is not text, or systemId is not a GUID.', 'Send every parameter as text, and systemId as a GUID.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::UnknownParameter, 'An undeclared key was sent.', 'Remove the unknown key.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::MultipleErrors, 'More than one parameter is wrong; every problem is listed.', 'Correct every listed parameter before you send the request again.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PermissionDenied, 'The Manufacturing read role is missing, or the Business Central role of the user cannot read data the report uses or run the report.', 'Ask an administrator for one of the permission sets BIFROST Read ori, BIFROST Full ori or BIFROST Mfg ori, and for a Business Central role that can read production orders and run the report.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::RecordNotFound, 'No production order matches the identifiers.', 'Read production orders with Data.Records.Get and check no, systemId and status.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::AmbiguousRecord, 'The number exists with more than one status; the text lists the statuses.', 'Send status with one of the listed values, or send systemId.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConflictingIdentifiers, 'systemId names an order with another number or status.', 'Send identifiers that belong to the same order.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'No report is selected, the selected report is not built on production orders, it has no layout that can be saved as PDF, it failed, or it has nothing to print for the order.', 'Follow the next step of the answer: add the missing lines, or choose another report on the page Report Selection - Production.'));
    end;

    /// <summary>Declares a read; only a staged file is ever saved.</summary>
    /// <param name="Effect">Receives the effect.</param>
    internal procedure GetEffect(var Effect: JsonObject)
    var
        Preconditions: JsonArray;
    begin
        Effect.Add('effect', 'read');
        Effect.Add('idempotent', true);
        Effect.Add('permissionSet', 'BIFROST Read ori, BIFROST Full ori or BIFROST Mfg ori');
        Effect.Add('changes', 'Nothing in Business Central changes: whatever the report does is rolled back. output staged stores the PDF as a new staged file on each call.');
        Preconditions.Add('The user has a Business Central role that can read production orders and the other data the report uses.');
        Preconditions.Add('The user can run the report. The right to run it comes from the Business Central role, not from the Bifrost role.');
        Effect.Add('preconditions', Preconditions);
    end;

    /// <summary>Names the operations around a print.</summary>
    /// <param name="Related">Receives the related types.</param>
    internal procedure GetRelated(var Related: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Related.Add(Contract.RelatedEntry('Manufacturing.ProductionOrder.ChangeStatus', 'Release the order before its documents go to the shop floor.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.ComponentAvailability.Get', 'Read the component figures behind the shortage list.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.ProductionOrder.Refresh', 'Calculate routing lines and components before the order is released.'));
        Related.Add(Contract.RelatedEntry('Data.Records.Get', 'Find production orders and their identifiers.'));
    end;

    /// <summary>Explains when to print.</summary>
    /// <param name="Workflow">Receives the workflow.</param>
    internal procedure GetWorkflow(var Workflow: JsonObject)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(Contract.WorkflowStep('Manufacturing.ProductionOrder.ChangeStatus', 'Release the order. Use the no and systemId it returns.'));
        Steps.Add(Contract.WorkflowStep('Manufacturing.ProductionOrder.Print', 'Print one document per call, for example jobCard and then pickingList.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'In a playbook, send output staged and pass @N.stagingId (N = the step number of this print) to the next step.');
    end;

    /// <summary>Provides one inline and one staged example.</summary>
    /// <param name="Examples">Receives the examples.</param>
    internal procedure GetExamples(var Examples: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(Contract.Example(
            'Print the job card of a released order',
            '{"no":"101001","status":"Released","document":"jobCard"}',
            '{"status":"Success","document":"jobCard","documentNo":"101001","orderStatus":"Released","reportId":99000762,"reportName":"Prod. Order - Job Card","fileName":"jobCard-101001.pdf","mimeType":"application/pdf","sizeBytes":48213,"contentBase64":"JVBERi0x..."}'));
        Examples.Add(Contract.Example(
            'Print the picking list in Icelandic as a staged file for a playbook',
            '{"no":"101001","document":"pickingList","languageCode":"ISL","output":"staged"}',
            '{"status":"Success","document":"pickingList","documentNo":"101001","orderStatus":"Released","reportId":99000766,"reportName":"Prod. Order - Picking List","fileName":"pickingList-101001.pdf","mimeType":"application/pdf","sizeBytes":39120,"staged":true,"stagingId":"<new stagingId>","contentType":"application/pdf","byteSize":39120}'));
    end;

    /// <summary>Summarizes the operation.</summary>
    /// <param name="Overview">Receives the overview.</param>
    internal procedure GetOverview(var Overview: Text)
    begin
        Overview := 'Print one shop-floor document of a production order as PDF: the job card, the material requisition, the shortage list or the picking list. The PDF comes back as base64 or as a staged file. An order can be printed whatever its status is. Nothing in Business Central changes.';
    end;

    /// <summary>Explains report choice, layouts and what counts as nothing to print.</summary>
    /// <param name="Notes">Receives the notes.</param>
    internal procedure GetNotes(var Notes: Text)
    begin
        Notes := 'Report: jobCard, materialRequisition and shortageList use the first line on the page Report Selection - Production (usages M1, M2 and M3). pickingList has no such setup in Business Central and always uses report 99000766. ' +
            'A report the company chose itself must be built on production orders and must respect the filter on Status and No. that it is given; its content is not checked. ' +
            'Layout: a layout named on the report selection line wins, otherwise the layout the company uses for the report. An Excel layout cannot become a PDF, so the Word layout of the report is used for this call, or an RDLC layout that is not obsolete. The layout selection of the company does not change. ' +
            'Nothing to print is PreconditionFailed, never an empty PDF: a job card needs a routing line, a material requisition and a picking list need a component with a remaining quantity, a shortage list needs a component that is short, and the picking list of a finished order is empty. ' +
            'A report that shows a dialog or fails is also PreconditionFailed. ' +
            'Whatever the report changes is rolled back, and a Commit in the report is ignored. Work a report starts in another session is outside that protection. ' +
            'Not offered: Gantt chart, item labels, sending to a printer and e-mail.';
    end;
}
