using System.Text.Json.Serialization;

namespace AutoTrack.Models.JobCards;

public static class JobCardStatus
{
    public const string Pending = "Pending";
    public const string InProgress = "In Progress";
    public const string WaitingForParts = "Waiting for Parts";
    public const string Completed = "Completed";

    public static readonly string[] All = [Pending, InProgress, WaitingForParts, Completed];

    public static bool IsValid(string? status) => status != null && All.Contains(status);
}

public enum JobCardError
{
    NotFound,
    Invalid,
    Conflict,
    Locked,
    OutOfStock,
    Forbidden
}

/// <summary>An expected business error. The API turns it into a 4xx response.</summary>
public class JobCardException(JobCardError error, string message) : Exception(message)
{
    public JobCardError Error { get; } = error;
}

// ---------- lines ----------

public class JobTaskLine
{
    public int Id { get; set; }
    public string Description { get; set; } = "";
    public bool IsDone { get; set; }
    public int SortOrder { get; set; }
}

public class JobPartLine
{
    public int Id { get; set; }
    public string PartName { get; set; } = "";
    public int Quantity { get; set; } = 1;
    public decimal UnitPrice { get; set; }
    public decimal LineTotal => Quantity * UnitPrice;
}

public class JobLabourLine
{
    public int Id { get; set; }
    public string Description { get; set; } = "";
    public decimal Hours { get; set; } = 1;
    public decimal Rate { get; set; }
    public decimal LineTotal => Hours * Rate;
}

// ---------- reading ----------

/// <summary>One row of the job list (from vw_JobBoard).</summary>
public class JobCardSummary
{
    public int Id { get; set; }
    public string JobNo { get; set; } = "";
    public string VehicleNo { get; set; } = "";
    public string CustomerName { get; set; } = "";
    public string Complaint { get; set; } = "";
    public string Status { get; set; } = "";
    public DateTime DateOpened { get; set; }
    public string? MechanicId { get; set; }
    public string? MechanicName { get; set; }
    public decimal PartsTotal { get; set; }
    public decimal LabourTotal { get; set; }
    public decimal GrandTotal { get; set; }
    public int? InvoiceId { get; set; }
}

/// <summary>A full job card with its tasks, parts and labour.</summary>
public class JobCardDetail
{
    public int Id { get; set; }
    public string JobNo { get; set; } = "";
    public string VehicleNo { get; set; } = "";
    public string? CustomerId { get; set; }
    public string CustomerName { get; set; } = "";
    public string Complaint { get; set; } = "";
    public string? Notes { get; set; }
    public string Status { get; set; } = JobCardStatus.Pending;
    public DateTime DateOpened { get; set; }
    public string? MechanicId { get; set; }
    public string? MechanicName { get; set; }
    public int? InvoiceId { get; set; }
    public string? InvoiceNo { get; set; }
    public DateTime? CompletedAt { get; set; }

    [JsonIgnore]
    public byte[] RowVersionBytes { get; set; } = [];

    /// <summary>Send this back when you update, so two people cannot overwrite each other.</summary>
    public string RowVersion => Convert.ToBase64String(RowVersionBytes);

    public List<JobTaskLine> Tasks { get; set; } = new();
    public List<JobPartLine> Parts { get; set; } = new();
    public List<JobLabourLine> Labour { get; set; } = new();

    public decimal PartsTotal => Parts.Sum(p => p.LineTotal);
    public decimal LabourTotal => Labour.Sum(l => l.LineTotal);
    public decimal GrandTotal => PartsTotal + LabourTotal;
}

public class PagedResult<T>
{
    public List<T> Items { get; set; } = new();
    public int Total { get; set; }
    public int Page { get; set; }
    public int PageSize { get; set; }
    public int TotalPages => PageSize <= 0 ? 0 : (int)Math.Ceiling(Total / (double)PageSize);
}

public class JobCardSearchCriteria
{
    public string? VehicleNo { get; set; }
    public string? MechanicId { get; set; }
    public string? Status { get; set; }
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
    public int Page { get; set; } = 1;
    public int PageSize { get; set; } = 20;
}

public class MechanicOption
{
    public string Id { get; set; } = "";
    public string FullName { get; set; } = "";
}

// ---------- writing ----------

/// <summary>Create or update a whole job card. The lists replace the saved lines.</summary>
public class JobCardSaveRequest
{
    public string VehicleNo { get; set; } = "";
    public string CustomerName { get; set; } = "";
    public string Complaint { get; set; } = "";
    public string? Notes { get; set; }
    public DateTime? DateOpened { get; set; }
    public string? MechanicId { get; set; }
    public string Status { get; set; } = JobCardStatus.Pending;

    /// <summary>Required when updating (copy it from the GET response).</summary>
    public string? RowVersion { get; set; }

    public List<JobTaskLine> Tasks { get; set; } = new();
    public List<JobPartLine> Parts { get; set; } = new();
    public List<JobLabourLine> Labour { get; set; } = new();
}

public class AssignMechanicRequest
{
    public string MechanicId { get; set; } = "";
}

public class ChangeStatusRequest
{
    public string Status { get; set; } = "";
}

public class TaskDoneRequest
{
    public bool IsDone { get; set; }
}

public class CompletionResult
{
    public int JobCardId { get; set; }
    public int InvoiceId { get; set; }
    public string InvoiceNo { get; set; } = "";
    public decimal TotalAmount { get; set; }
}

public class PartAvailability
{
    public string PartName { get; set; } = "";
    public int Requested { get; set; }
    public decimal Available { get; set; }
    public bool IsAvailable { get; set; }
    public decimal? UnitPrice { get; set; }
}

public class JobStatusHistoryEntry
{
    public long Id { get; set; }
    public string? OldStatus { get; set; }
    public string NewStatus { get; set; } = "";
    public string ChangedBy { get; set; } = "";
    public DateTime ChangedAt { get; set; }
}

public class JobTimeEntry
{
    public int Id { get; set; }
    public int JobCardId { get; set; }
    public string MechanicId { get; set; } = "";
    public string? MechanicName { get; set; }
    public DateTime StartedAt { get; set; }
    public DateTime? StoppedAt { get; set; }
    public decimal Hours { get; set; }
}

public class JobTimeSummary
{
    public List<JobTimeEntry> Entries { get; set; } = new();
    public decimal TotalHours => Entries.Sum(e => e.Hours);
}
