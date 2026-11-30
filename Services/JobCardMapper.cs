using AutoTrack.Models;
using AutoTrack.Models.JobCards;

namespace AutoTrack.Services;

/// <summary>Converts between the job card screens' view model and the backend models.</summary>
public static class JobCardMapper
{
    public static JobCardViewModel ToViewModel(JobCardDetail job) => new()
    {
        Id = job.Id,
        JobNo = job.JobNo,
        VehicleNo = job.VehicleNo,
        CustomerName = job.CustomerName,
        Complaint = job.Complaint,
        Mechanic = job.MechanicName ?? "",
        Status = job.Status,
        DateOpened = job.DateOpened,
        Notes = job.Notes,
        RowVersion = job.RowVersion,
        Tasks = job.Tasks.Select(task => new JobTaskItem { Description = task.Description, Done = task.IsDone }).ToList(),
        Parts = job.Parts.Select(part => new JobPartItem
        {
            PartName = part.PartName,
            Quantity = part.Quantity,
            UnitPrice = part.UnitPrice
        }).ToList(),
        Labour = job.Labour.Select(line => new JobLabourItem
        {
            Description = line.Description,
            Hours = line.Hours,
            Rate = line.Rate
        }).ToList()
    };

    /// <summary>The mechanic is chosen by name on the form, so the caller passes the resolved user id.</summary>
    public static JobCardSaveRequest ToSaveRequest(JobCardViewModel model, string? mechanicId) => new()
    {
        VehicleNo = model.VehicleNo,
        CustomerName = model.CustomerName,
        Complaint = model.Complaint,
        Notes = model.Notes,
        DateOpened = model.DateOpened,
        MechanicId = mechanicId,
        Status = model.Status,
        RowVersion = model.RowVersion,
        Tasks = (model.Tasks ?? new())
            .Select(task => new JobTaskLine { Description = task.Description ?? "", IsDone = task.Done }).ToList(),
        Parts = (model.Parts ?? new())
            .Select(part => new JobPartLine
            {
                PartName = part.PartName ?? "",
                Quantity = part.Quantity,
                UnitPrice = part.UnitPrice
            }).ToList(),
        Labour = (model.Labour ?? new())
            .Select(line => new JobLabourLine
            {
                Description = line.Description ?? "",
                Hours = line.Hours,
                Rate = line.Rate
            }).ToList()
    };
}
