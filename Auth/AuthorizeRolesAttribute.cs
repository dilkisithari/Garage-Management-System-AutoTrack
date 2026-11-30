using Microsoft.AspNetCore.Authorization;

namespace AutoTrack.Auth;

/// <summary>
/// Role check for controllers and actions. A signed-in user must have AT LEAST ONE
/// of the listed roles. Everyone on the team uses this attribute.
///
///   [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)]
///   public class QuotationsController : Controller { ... }
///
/// Not signed in  -> API: 401, pages: redirect to the login page.
/// Wrong role     -> API: 403, pages: redirect to the access denied page.
/// </summary>
[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, AllowMultiple = true, Inherited = true)]
public class AuthorizeRolesAttribute : AuthorizeAttribute
{
    public AuthorizeRolesAttribute(params string[] roles)
    {
        if (roles.Length == 0)
            throw new ArgumentException("List at least one role.", nameof(roles));

        Roles = string.Join(",", roles);
    }
}
