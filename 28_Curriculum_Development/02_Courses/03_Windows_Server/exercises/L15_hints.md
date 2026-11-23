# L15 Knowledge Check — Hints

1. The key difference is where the application code runs. In one model, it runs inside the IIS worker process. In the other, it runs in a separate process alongside IIS. Which requires a reverse proxy step?

2. The bundle bundles two things: the .NET runtime and the IIS module. What is the module called?

3. The dotnet CLI verb for packaging an application for deployment is a single word. It takes a configuration flag and an output path.

4. IIS reads the certificate from a Windows certificate store. It is the Personal store but for the Local Computer (not the Current User). What is the PowerShell path to it?

5. AD has a service that automatically distributes certificates to domain members. What Group Policy feature handles trust distribution?

6. The cmdlet starts with Get-Certificate. It needs a template name and a DNS name for the SAN.

7. You need two things: an HTTP binding that listens on port 80, and a rule that sends those requests to the HTTPS URL. What IIS feature creates URL-based redirect rules?

8. The module's name suggests it is specific to ASP.NET Core. It is installed as part of the Hosting Bundle.
