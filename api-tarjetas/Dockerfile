FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src

COPY ApiTarjetas.csproj packages.lock.json ./
RUN dotnet restore ApiTarjetas.csproj --locked-mode

COPY . ./
RUN dotnet publish ApiTarjetas.csproj \
    -c Release \
    -o /app/publish \
    --no-restore \
    /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
LABEL com.fintechnova.grupo=grupo16
WORKDIR /app

ENV PORT=8080
EXPOSE 8080

COPY --from=build /app/publish .

USER $APP_UID
ENTRYPOINT ["dotnet", "ApiTarjetas.dll"]
