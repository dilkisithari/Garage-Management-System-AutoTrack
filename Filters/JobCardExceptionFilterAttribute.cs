using AutoTrack.Models.JobCards;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace AutoTrack.Filters;

/// <summary>
/// Turns a JobCardException into a clean JSON error (404, 400, 409, 422...)
/// so the API actions do not need their own try/catch blocks.
/// </summary>
public class JobCardExceptionFilterAttribute : ExceptionFilterAttribute
{
    public override void OnException(ExceptionContext context)
    {
        if (context.Exception is not JobCardException ex)
            return;

        var status = ex.Error switch
        {
            JobCardError.NotFound => StatusCodes.Status404NotFound,
            JobCardError.Invalid => StatusCodes.Status400BadRequest,
            JobCardError.Forbidden => StatusCodes.Status403Forbidden,
            JobCardError.OutOfStock => StatusCodes.Status422UnprocessableEntity,
            _ => StatusCodes.Status409Conflict
        };

        context.Result = new ObjectResult(new ProblemDetails
        {
            Status = status,
            Title = ex.Error.ToString(),
            Detail = ex.Message
        })
        { StatusCode = status };
        context.ExceptionHandled = true;
    }
}
