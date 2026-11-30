using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using AutoTrack.Auth;
using AutoTrack.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;

namespace AutoTrack.Controllers.Api;

public class ApiLoginRequest
{
    [Required] public string Username { get; set; } = "";
    [Required] public string Password { get; set; } = "";
    public bool RememberMe { get; set; }
}

public class ApiRegisterRequest
{
    [Required, StringLength(80, MinimumLength = 3)]
    public string FullName { get; set; } = "";

    [Required, EmailAddress, StringLength(120)]
    public string Email { get; set; } = "";

    [Required, RegularExpression(@"^\+?[0-9\s\-]{9,15}$", ErrorMessage = "Enter a valid phone number.")]
    public string Phone { get; set; } = "";

    [Required, StringLength(100, MinimumLength = 12)]
    public string Password { get; set; } = "";
}

/// <summary>
/// Login and registration API (Option 1). ASP.NET Core Identity with salted password hashing,
/// cookie sign-in, and the four roles Owner, FrontDesk, Mechanic and Customer.
/// Sign-in changes the antiforgery token, so call GET /api/antiforgery-token again after login.
/// </summary>
[ApiController]
[AutoValidateAntiforgeryToken]
[Route("api/auth")]
public class AuthApiController(
    UserManager<AutoTrackUser> users,
    SignInManager<AutoTrackUser> signInManager,
    AutoTrackDbContext db) : ControllerBase
{
    /// <summary>Public self-registration. New accounts always get the Customer role.</summary>
    [AllowAnonymous]
    [HttpPost("register")]
    public async Task<IActionResult> Register([FromBody] ApiRegisterRequest request)
    {
        var user = new AutoTrackUser
        {
            UserName = request.Email.Trim(),
            Email = request.Email.Trim(),
            FullName = request.FullName.Trim(),
            PhoneNumber = request.Phone.Trim(),
            EmailConfirmed = true
        };

        await using var transaction = await db.Database.BeginTransactionAsync();
        var created = await users.CreateAsync(user, request.Password);
        if (!created.Succeeded)
            return IdentityProblem(created);

        var assigned = await users.AddToRoleAsync(user, AppRoles.Customer);
        if (!assigned.Succeeded)
            return IdentityProblem(assigned);

        await transaction.CommitAsync();
        return StatusCode(StatusCodes.Status201Created, new { user.Id, user.Email, user.FullName, Roles = new[] { AppRoles.Customer } });
    }

    [AllowAnonymous]
    [HttpPost("login")]
    public async Task<IActionResult> Login([FromBody] ApiLoginRequest request)
    {
        var name = request.Username.Trim();
        var user = await users.FindByNameAsync(name) ?? await users.FindByEmailAsync(name);
        if (user == null || !user.IsActive)
            return Unauthorized(new ProblemDetails { Status = 401, Title = "Invalid username or password." });

        var result = await signInManager.PasswordSignInAsync(user, request.Password, request.RememberMe, lockoutOnFailure: true);
        if (result.IsLockedOut)
            return StatusCode(StatusCodes.Status423Locked,
                new ProblemDetails { Status = 423, Title = "Account locked", Detail = "Too many failed attempts. Try again in 15 minutes." });
        if (!result.Succeeded)
            return Unauthorized(new ProblemDetails { Status = 401, Title = "Invalid username or password." });

        return Ok(new
        {
            user.Id,
            user.Email,
            user.FullName,
            Roles = await users.GetRolesAsync(user)
        });
    }

    [Authorize]
    [HttpPost("logout")]
    public async Task<IActionResult> Logout()
    {
        await signInManager.SignOutAsync();
        return NoContent();
    }

    /// <summary>Who am I? Returns the signed-in user and roles.</summary>
    [Authorize]
    [HttpGet("me")]
    public async Task<IActionResult> Me()
    {
        var user = await users.GetUserAsync(User);
        if (user == null)
            return Unauthorized();

        return Ok(new
        {
            user.Id,
            user.Email,
            user.FullName,
            Phone = user.PhoneNumber,
            Roles = User.FindAll(ClaimTypes.Role).Select(claim => claim.Value).ToArray()
        });
    }

    private IActionResult IdentityProblem(IdentityResult result)
    {
        foreach (var error in result.Errors)
            ModelState.AddModelError(error.Code, error.Description);
        return ValidationProblem(ModelState);
    }
}
