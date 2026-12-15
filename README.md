# Weather

[![iOS CI](https://github.com/LeonardoDaCostaAguiar/Weather/actions/workflows/ios-ci.yml/badge.svg?branch=main)](https://github.com/LeonardoDaCostaAguiar/Weather/actions/workflows/ios-ci.yml)

Weather is an iOS weather app that shows current conditions and a 5-day forecast. It retrieves weather data from the [Open-Meteo API](https://open-meteo.com/) and presents it in a SwiftUI neumorphic interface with light and dark modes.

## Features

- Search for a city or use your approximate location
- View current conditions, a 5-day forecast, a temperature chart, and a map
- Support for English, Brazilian Portuguese, and Spanish
- Two widgets: current weather and current weather with a 5-day forecast
- Light and dark mode
- Pull-to-refresh, with the last update time shown in the app
- CarPlay widget available on iOS 26 or later

## Requirements

- iOS 17.6 or later
- Xcode 26 or later to build the project

## Privacy

Weather uses approximate location only to fetch the forecast for your region. Coordinates and the name of a searched city are sent to Open-Meteo to retrieve weather data. The last loaded city, its coordinates, and its forecast are stored on the device in an App Group so the widgets can display them. Weather requires no account and has no advertising or tracking.

## Data attribution

Weather data: [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0), presented without changing the reported values.

## Architecture

The app follows the Model–View–ViewModel (MVVM) architecture, separating the presentation layer from the app's data and logic.

## Built With

- Swift
- SwiftUI
- MVVM
- [Open-Meteo API](https://open-meteo.com/)
- Neumorphic visual design

## Author

Created by **Leonardo da Costa Aguiar**.
