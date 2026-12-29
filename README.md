# Weather

[![iOS CI](https://github.com/LeonardoDaCostaAguiar/Weather/actions/workflows/ios-ci.yml/badge.svg?branch=main)](https://github.com/LeonardoDaCostaAguiar/Weather/actions/workflows/ios-ci.yml)

Weather is an iOS weather app that shows current conditions and a 5-day forecast. It retrieves weather data from the [Open-Meteo API](https://open-meteo.com/) and presents it in a SwiftUI neumorphic interface with light and dark modes.

## Features

- Search for a city or use your approximate location
- View current conditions, a 5-day forecast, a temperature chart, and a map of the city
- See rain probability, likely volume range, and forecast confidence for the coming hours
- Support for English, Brazilian Portuguese, and Spanish
- Two Home Screen widgets: a small current-weather widget and a medium widget with current weather plus the next four days
- Light and dark mode
- Pull-to-refresh, with the last update time shown in the app

## Requirements

- iOS 17.6 or later
- Xcode 27 or later to build the project

## Privacy

Weather uses approximate location only to fetch the forecast for your region. Coordinates and the name of a searched city are sent to Open-Meteo to retrieve weather data.

The following data is stored on the device in an App Group shared by the app and its widgets:

- The last loaded city, its coordinates, and its forecast snapshot, so the widgets can display them
- Language and measurement-system settings
- A rain-confidence cache keyed by coordinates rounded to two decimal places; a cached forecast is treated as fresh for 6 hours and may be used as a stale fallback for up to 24 hours
- Rain-alert settings and a history of the periods already alerted, recorded as city name plus period start and limited to the most recent 64 entries, so the same period is not alerted twice

Weather requires no account and has no advertising or tracking.

## Data attribution

Weather data: [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0), presented without changing the reported values.

Severe-weather warnings for Brazil: [INMET](https://avisos.inmet.gov.br/), Instituto Nacional de Meteorologia, shown with source credit and a link to the official warning. An optional local notification fires once per warning and city when the app updates or iOS allows a background check; there is no server push.

## Author

Created by **Leonardo da Costa Aguiar**.
