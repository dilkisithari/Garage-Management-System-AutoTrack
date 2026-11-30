namespace AutoTrack.Auth;

/// <summary>
/// The four AutoTrack roles. Use these constants instead of typing role names,
/// for example [AuthorizeRoles(AppRoles.Owner, AppRoles.FrontDesk)].
/// </summary>
public static class AppRoles
{
    public const string Owner = "Owner";
    public const string FrontDesk = "FrontDesk";
    public const string Mechanic = "Mechanic";
    public const string Customer = "Customer";

    public static readonly string[] All = [Owner, FrontDesk, Mechanic, Customer];
}
