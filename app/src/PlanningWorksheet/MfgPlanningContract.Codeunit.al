namespace Origo.Bifrost.Manufacturing;

using Origo.Bifrost;

/// <summary>Public English contract for production planning worksheet carry out; runtime refusals and discovery are localized.</summary>
codeunit 10077121 "Mfg Planning Contract ori"
{
    Access = Internal;

    /// <summary>Describes the versioned JSON envelope.</summary>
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

    /// <summary>Names the worksheet and optional line selection.</summary>
    internal procedure GetTarget(var Target: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(Contract.TargetEntry('data.worksheetTemplateName', 'string', 'The planning worksheet template name.'));
        Target.Add(Contract.TargetEntry('data.journalBatchName', 'string', 'The worksheet batch name.'));
        Target.Add(Contract.TargetEntry('data.lineNos', 'array', 'Optional positive integer line numbers; duplicates count once.'));
    end;

    /// <summary>Lists all accepted parameters and deterministic defaults.</summary>
    internal procedure GetParameters(var Parameters: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('worksheetTemplateName', 'string', true, 'Planning worksheet template name, at most 10 characters.'));
        Parameters.Add(Contract.Parameter('journalBatchName', 'string', true, 'Worksheet batch name, at most 10 characters.'));
        Parameters.Add(Contract.Parameter('lineNos', 'array', false, 'Positive integer line numbers. Omitted: accepted production suggestions in this worksheet. Empty array is refused. Unknown lines are refused; duplicates are removed. Explicitly selected ineligible lines are listed in skipped.'));
        Parameters.Add(Contract.Parameter('prodOrderStatus', 'string', false, 'Planned or FirmPlanned (default) for new orders only. Existing order status stays unchanged. Printing, copying to another worksheet and Released are not offered.'));
        Parameters.Add(Contract.Parameter('expectedCount', 'integer', false, 'Confirm the number of unique eligible production worksheet lines. Omitted: ConfirmationRequired; a different count: ConfirmationMismatch. Neither refusal writes business or worksheet data.'));
    end;

    /// <summary>Describes success and the order snapshots.</summary>
    internal procedure GetResponse(var Response: JsonObject)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        Fields: JsonArray;
    begin
        Fields.Add(Contract.ResponseField('status', 'string', 'Success; refusals return the standard Error envelope.'));
        Fields.Add(Contract.ResponseField('createdOrders', 'array', 'Each {lineNo, no, status, itemNo, quantity, dueDate, startingDate, endingDate}; dates use ISO format.'));
        Fields.Add(Contract.ResponseField('changedOrders', 'array', 'Each {lineNo, no, before, after}; before and after contain no, status, itemNo, quantity, dueDate, startingDate and endingDate.'));
        Fields.Add(Contract.ResponseField('skipped', 'array', 'Each {lineNo, reasonCode, reason, nextStep}. Stable codes: notAccepted, notProduction, unsupportedAction. Text is localized. The PreconditionFailed refusal for a selection without eligible lines also returns this array; it is empty when lineNos is omitted and the worksheet has no accepted production lines.'));
        Fields.Add(Contract.ResponseField('carriedOutCount', 'integer', 'Number of unique eligible worksheet lines consumed.'));
        Fields.Add(Contract.ResponseField('nextStep', 'string', 'Localized guidance for reviewing orders and carrying out other replenishment types.'));
        Response.Add('contentType', 'text/json');
        Response.Add('fields', Fields);
    end;

    /// <summary>Declares structured refusals, each with an error log and nextStep.</summary>
    internal procedure GetErrors(var Errors: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::MissingParameter, 'A worksheet template or batch name is missing or blank.', 'Supply worksheetTemplateName and journalBatchName.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::InvalidParameterFormat, 'A JSON value has the wrong type, or lineNos contains a non-integer or non-positive value.', 'Send strings for names and status; positive integers in lineNos; an integer expectedCount.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::InvalidParameter, 'An empty selection, unsupported status or overlong name was supplied.', 'Omit lineNos or send a nonempty selection; use Planned or FirmPlanned.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::UnknownParameter, 'An undeclared key was supplied.', 'Remove the unknown key.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::RecordNotFound, 'The worksheet, selected line or referenced order or line does not exist.', 'Read the current worksheet and referenced orders with Data.Records.Get.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'No eligible lines, a Released or unsupported order status, Omit Commit, a changed selection or a native validation failure. The entire selection stays unchanged. When no line is eligible, the refusal also returns skipped with the line numbers and reasons.', 'Review the entries in skipped and the returned error. For Released date changes use Manufacturing.ProductionOrder.Reschedule, otherwise handle manually in Business Central.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PermissionDenied, 'The caller has no Manufacturing write permission.', 'Ask an administrator for BIFROST Mfg ori or BIFROST Full ori and native worksheet and production permissions.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConfirmationRequired, 'expectedCount was omitted.', 'Review the count and repeat with expectedCount equal to unique eligible lines.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::ConfirmationMismatch, 'expectedCount differs from unique eligible lines.', 'Read the worksheet again and confirm the current count.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::MultipleErrors, 'Several request problems were collected.', 'Correct every returned error before retrying.'));
    end;

    /// <summary>Declares a committing write with local count confirmation.</summary>
    internal procedure GetEffect(var Effect: JsonObject)
    begin
        Effect.Add('effect', 'write');
        Effect.Add('idempotent', false);
        Effect.Add('permissionSet', 'BIFROST Mfg ori or BIFROST Full ori, plus native permissions');
        Effect.Add('count', 'unique eligible production worksheet lines');
        Effect.Add('changes', 'Commits production orders and consumes the carried-out worksheet working lines. New, Change Qty., Reschedule and Resched. & Chg. Qty. only. The complete selection is revalidated and applied atomically; a later failure rolls back earlier changes and worksheet removals.');
    end;

    /// <summary>Names related worksheet and production operations.</summary>
    internal procedure GetRelated(var Related: JsonArray)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        if Enum::"Message Type ori".Names().Contains('Inventory.PlanningWorksheet.Calculate') then
            Related.Add(Contract.RelatedEntry('Inventory.PlanningWorksheet.Calculate', 'Calculate suggestions from demand before carrying them out.'));
        if Enum::"Message Type ori".Names().Contains('Inventory.PlanningWorksheet.CarryOut') then
            Related.Add(Contract.RelatedEntry('Inventory.PlanningWorksheet.CarryOut', 'Carry out purchase, transfer and assembly suggestions.'));
        Related.Add(Contract.RelatedEntry('Manufacturing.ProductionOrder.Reschedule', 'Apply supported date changes to an existing order, including Released.'));
        Related.Add(Contract.RelatedEntry('Data.Records.Get', 'Review worksheet lines and resulting production orders.'));
    end;

    /// <summary>Explains preview and confirmation.</summary>
    internal procedure GetWorkflow(var Workflow: JsonObject)
    var
        Contract: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        if Enum::"Message Type ori".Names().Contains('Inventory.PlanningWorksheet.Calculate') then
            Steps.Add(Contract.WorkflowStep('Inventory.PlanningWorksheet.Calculate', 'Calculate and review suggestions; accept the production lines to carry out.'));
        Steps.Add(Contract.WorkflowStep('Manufacturing.PlanningWorksheet.CarryOut', 'Omit expectedCount to obtain the eligible count without writing.'));
        Steps.Add(Contract.WorkflowStep('Manufacturing.PlanningWorksheet.CarryOut', 'Repeat with the confirmed count. Review resulting orders and skipped lines.'));
        Workflow.Add('steps', Steps);
    end;

    /// <summary>Shows a count-confirmed request.</summary>
    internal procedure GetExamples(var Examples: JsonArray)
    var
        Example: JsonObject;
        Request: JsonObject;
        Data: JsonObject;
    begin
        Data.Add('worksheetTemplateName', 'PLAN');
        Data.Add('journalBatchName', 'DEFAULT');
        Data.Add('prodOrderStatus', 'FirmPlanned');
        Data.Add('expectedCount', 1);
        Request.Add('type', 'Manufacturing.PlanningWorksheet.CarryOut');
        Request.Add('data', Data);
        Example.Add('title', 'Carry out one accepted production suggestion');
        Example.Add('request', Request);
        Examples.Add(Example);
    end;

    /// <summary>Returns the English-only overview.</summary>
    internal procedure GetOverview(var Overview: Text)
    var
        OverviewLbl: Label 'Carries out accepted production planning suggestions for Planned and Firm Planned orders. New suggestions create production orders with planning routing and components; change suggestions update quantity and dates through standard production routines. Confirm the number of unique eligible lines with expectedCount. This write commits.', Locked = true;
    begin
        Overview := OverviewLbl;
    end;

    /// <summary>Returns the English-only deletion and transaction boundaries.</summary>
    internal procedure GetNotes(var Notes: Text)
    var
        NotesLbl: Label 'Cancel is skipped and never deletes a production order or line. Zero eligible lines is refused before confirmation. An accepted production suggestion targeting Released refuses the whole request before confirmation. Non-production lines point to Inventory.PlanningWorksheet.CarryOut. Carried-out worksheet working lines are removed; native reservation and derived planning/tracking upkeep is allowed. No posting, printing or worksheet-copy option is offered. Omit Commit is refused. All eligible lines are revalidated inside one transaction, with internal commits forbidden.', Locked = true;
    begin
        Notes := NotesLbl;
    end;
}
