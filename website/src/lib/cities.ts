// Indian cities for birth place / panchang, with latitude and longitude (degrees). 0.05° is far finer than a kundli needs.
// India only, because the kundli maths on the server reads birth time as IST.
export type City = { label: string; lat: number; lon: number };

const BY_STATE: Record<string, string> = {
  "Andaman & Nicobar": "Port Blair 11.62 92.73",
  "Andhra Pradesh": "Anantapur 14.68 77.60,Chittoor 13.22 79.10,Eluru 16.71 81.10,Guntur 16.31 80.44,Kadapa 14.47 78.82,Kakinada 16.99 82.25,Kurnool 15.83 78.04,Nellore 14.44 79.99,Ongole 15.51 80.05,Rajahmundry 17.00 81.80,Srikakulam 18.30 83.90,Tirupati 13.63 79.42,Vijayawada 16.51 80.65,Visakhapatnam 17.69 83.22,Vizianagaram 18.11 83.40",
  "Arunachal Pradesh": "Itanagar 27.08 93.61,Tawang 27.59 91.87",
  Assam: "Dhubri 26.02 89.98,Dibrugarh 27.47 94.91,Guwahati 26.14 91.74,Jorhat 26.75 94.20,Nagaon 26.35 92.68,Silchar 24.83 92.78,Tezpur 26.63 92.80,Tinsukia 27.49 95.36",
  Bihar: "Arrah 25.56 84.66,Aurangabad 24.75 84.37,Begusarai 25.42 86.13,Bettiah 26.80 84.50,Bhagalpur 25.24 86.97,Bihar Sharif 25.20 85.52,Buxar 25.56 83.98,Chhapra 25.78 84.75,Darbhanga 26.15 85.90,Gaya 24.80 85.00,Hajipur 25.69 85.21,Katihar 25.54 87.58,Kishanganj 26.09 87.95,Madhubani 26.35 86.07,Motihari 26.65 84.92,Munger 25.38 86.47,Muzaffarpur 26.12 85.39,Patna 25.59 85.14,Purnia 25.78 87.47,Saharsa 25.88 86.60,Samastipur 25.86 85.78,Sasaram 24.95 84.03,Sitamarhi 26.59 85.49,Siwan 26.22 84.36",
  Chandigarh: "Chandigarh 30.73 76.78",
  Chhattisgarh: "Ambikapur 23.12 83.20,Bhilai 21.19 81.35,Bilaspur 22.08 82.14,Durg 21.19 81.28,Jagdalpur 19.07 82.03,Korba 22.36 82.75,Raigarh 21.90 83.40,Raipur 21.25 81.63,Rajnandgaon 21.10 81.03",
  "Dadra, Nagar Haveli, Daman & Diu": "Daman 20.40 72.83,Diu 20.71 70.99,Silvassa 20.27 73.01",
  Delhi: "New Delhi 28.61 77.21",
  Goa: "Margao 15.27 73.96,Panaji 15.49 73.83,Vasco da Gama 15.40 73.81",
  Gujarat: "Ahmedabad 23.02 72.57,Amreli 21.60 71.22,Anand 22.56 72.95,Bharuch 21.71 72.99,Bhavnagar 21.76 72.15,Bhuj 23.24 69.67,Dwarka 22.24 68.97,Gandhidham 23.08 70.13,Gandhinagar 23.22 72.65,Godhra 22.78 73.61,Jamnagar 22.47 70.06,Junagadh 21.52 70.46,Mehsana 23.59 72.38,Morbi 22.82 70.83,Nadiad 22.69 72.86,Navsari 20.95 72.93,Palanpur 24.17 72.43,Patan 23.85 72.13,Porbandar 21.64 69.63,Rajkot 22.30 70.80,Surat 21.17 72.83,Surendranagar 22.73 71.65,Vadodara 22.31 73.18,Valsad 20.61 72.93,Vapi 20.37 72.91,Veraval 20.91 70.37",
  Haryana: "Ambala 30.38 76.78,Bhiwani 28.79 76.14,Faridabad 28.41 77.31,Gurugram 28.46 77.03,Hisar 29.15 75.72,Jind 29.32 76.31,Kaithal 29.80 76.40,Karnal 29.69 76.99,Kurukshetra 29.97 76.85,Palwal 28.14 77.33,Panchkula 30.69 76.86,Panipat 29.39 76.97,Rewari 28.20 76.62,Rohtak 28.90 76.61,Sirsa 29.53 75.02,Sonipat 28.99 77.02,Yamunanagar 30.13 77.27",
  "Himachal Pradesh": "Dharamshala 32.22 76.32,Hamirpur 31.68 76.52,Kullu 31.96 77.11,Mandi 31.71 76.93,Manali 32.24 77.19,Shimla 31.10 77.17,Solan 30.91 77.10,Una 31.47 76.27",
  "Jammu & Kashmir": "Anantnag 33.73 75.15,Baramulla 34.20 74.34,Jammu 32.73 74.86,Kathua 32.39 75.52,Srinagar 34.08 74.80,Udhampur 32.92 75.14",
  Jharkhand: "Bokaro 23.67 86.15,Chaibasa 22.55 85.81,Daltonganj 24.04 84.07,Deoghar 24.48 86.70,Dhanbad 23.80 86.43,Dumka 24.27 87.25,Giridih 24.19 86.30,Gumla 23.04 84.54,Hazaribagh 23.99 85.36,Jamshedpur 22.80 86.20,Ramgarh 23.63 85.52,Ranchi 23.34 85.31",
  Karnataka: "Bagalkot 16.18 75.70,Ballari 15.14 76.92,Belagavi 15.85 74.50,Bengaluru 12.97 77.59,Bidar 17.91 77.52,Chikkamagaluru 13.32 75.77,Chitradurga 14.23 76.40,Davanagere 14.46 75.92,Hassan 13.00 76.10,Hosapete 15.27 76.39,Hubballi 15.36 75.12,Kalaburagi 17.33 76.83,Karwar 14.81 74.13,Kolar 13.14 78.13,Mandya 12.52 76.90,Mangaluru 12.91 74.86,Mysuru 12.30 76.64,Raichur 16.21 77.35,Shivamogga 13.93 75.57,Tumakuru 13.34 77.10,Udupi 13.34 74.74,Vijayapura 16.83 75.71",
  Kerala: "Alappuzha 9.50 76.34,Kannur 11.87 75.37,Kasaragod 12.50 74.99,Kochi 9.93 76.27,Kollam 8.89 76.61,Kottayam 9.59 76.52,Kozhikode 11.26 75.78,Malappuram 11.05 76.07,Palakkad 10.78 76.65,Thiruvananthapuram 8.52 76.94,Thrissur 10.53 76.21",
  Ladakh: "Kargil 34.56 76.13,Leh 34.15 77.58",
  Lakshadweep: "Kavaratti 10.57 72.64",
  "Madhya Pradesh": "Balaghat 21.81 80.19,Betul 21.91 77.90,Bhind 26.56 78.79,Bhopal 23.26 77.41,Burhanpur 21.31 76.23,Chhatarpur 24.92 79.59,Chhindwara 22.06 78.94,Damoh 23.83 79.44,Datia 25.67 78.46,Dewas 22.97 76.05,Dhar 22.60 75.30,Guna 24.65 77.31,Gwalior 26.22 78.18,Hoshangabad 22.75 77.73,Indore 22.72 75.86,Itarsi 22.61 77.76,Jabalpur 23.18 79.99,Katni 23.83 80.39,Khandwa 21.83 76.35,Khargone 21.82 75.61,Mandsaur 24.07 75.07,Morena 26.50 78.00,Neemuch 24.47 74.87,Panna 24.72 80.19,Ratlam 23.33 75.04,Rewa 24.53 81.30,Sagar 23.84 78.74,Satna 24.58 80.83,Sehore 23.20 77.08,Seoni 22.09 79.54,Shahdol 23.30 81.36,Shivpuri 25.42 77.66,Singrauli 24.20 82.67,Ujjain 23.18 75.78,Vidisha 23.53 77.81",
  Maharashtra: "Ahilyanagar (Ahmednagar) 19.09 74.74,Akola 20.70 77.01,Amravati 20.93 77.75,Beed 18.99 75.76,Bhandara 21.17 79.65,Bhiwandi 19.30 73.06,Bhusawal 21.05 75.79,Chandrapur 19.96 79.30,Chhatrapati Sambhajinagar (Aurangabad) 19.88 75.34,Dharashiv (Osmanabad) 18.18 76.04,Dhule 20.90 74.77,Gondia 21.46 80.20,Jalgaon 21.01 75.56,Jalna 19.84 75.88,Kalyan 19.24 73.13,Kolhapur 16.70 74.24,Latur 18.40 76.58,Mumbai 19.08 72.88,Nagpur 21.15 79.09,Nanded 19.15 77.31,Nashik 20.00 73.79,Navi Mumbai 19.03 73.03,Palghar 19.70 72.77,Parbhani 19.27 76.77,Pune 18.52 73.86,Ratnagiri 16.99 73.30,Sangli 16.85 74.58,Satara 17.68 74.00,Shirdi 19.77 74.48,Solapur 17.66 75.91,Thane 19.22 72.98,Wardha 20.75 78.60,Yavatmal 20.39 78.12",
  Manipur: "Imphal 24.82 93.94",
  Meghalaya: "Shillong 25.57 91.88,Tura 25.51 90.22",
  Mizoram: "Aizawl 23.73 92.72,Lunglei 22.89 92.73",
  Nagaland: "Dimapur 25.91 93.73,Kohima 25.67 94.11",
  Odisha: "Angul 20.84 85.10,Balasore 21.49 86.93,Baripada 21.93 86.73,Berhampur 19.31 84.79,Bhadrak 21.06 86.50,Bhubaneswar 20.30 85.82,Cuttack 20.46 85.88,Jeypore 18.86 82.57,Jharsuguda 21.86 84.01,Puri 19.81 85.83,Rourkela 22.26 84.85,Sambalpur 21.47 83.98",
  Puducherry: "Karaikal 10.93 79.84,Puducherry 11.94 79.81",
  Punjab: "Amritsar 31.63 74.87,Barnala 30.38 75.55,Bathinda 30.21 74.95,Fazilka 30.40 74.03,Firozpur 30.93 74.61,Gurdaspur 32.04 75.41,Hoshiarpur 31.53 75.91,Jalandhar 31.33 75.58,Kapurthala 31.38 75.38,Ludhiana 30.90 75.86,Moga 30.82 75.17,Mohali 30.70 76.72,Pathankot 32.27 75.65,Patiala 30.34 76.39,Rupnagar 30.97 76.53,Sangrur 30.25 75.84",
  Rajasthan: "Ajmer 26.45 74.64,Alwar 27.55 76.63,Banswara 23.55 74.44,Baran 25.10 76.51,Barmer 25.75 71.39,Beawar 26.10 74.32,Bharatpur 27.22 77.49,Bhilwara 25.35 74.64,Bikaner 28.02 73.31,Bundi 25.44 75.64,Chittorgarh 24.88 74.63,Churu 28.30 74.97,Dausa 26.89 76.34,Dholpur 26.70 77.89,Dungarpur 23.84 73.71,Hanumangarh 29.58 74.33,Jaipur 26.91 75.79,Jaisalmer 26.92 70.91,Jalore 25.35 72.62,Jhalawar 24.60 76.16,Jhunjhunu 28.13 75.40,Jodhpur 26.24 73.02,Karauli 26.50 77.02,Kota 25.21 75.86,Nagaur 27.20 73.74,Pali 25.77 73.32,Pushkar 26.49 74.55,Sawai Madhopur 26.01 76.35,Sikar 27.61 75.14,Sirohi 24.89 72.86,Sri Ganganagar 29.91 73.88,Tonk 26.17 75.79,Udaipur 24.59 73.71",
  Sikkim: "Gangtok 27.33 88.61",
  "Tamil Nadu": "Chennai 13.08 80.27,Coimbatore 11.02 76.96,Cuddalore 11.75 79.77,Dindigul 10.37 77.98,Erode 11.34 77.72,Hosur 12.74 77.83,Kanchipuram 12.84 79.70,Karur 10.96 78.08,Kumbakonam 10.96 79.38,Madurai 9.93 78.12,Nagercoil 8.18 77.43,Namakkal 11.22 78.17,Ooty 11.41 76.70,Rameswaram 9.29 79.31,Salem 11.66 78.15,Thanjavur 10.79 79.14,Thoothukudi 8.76 78.13,Tiruchirappalli 10.79 78.70,Tirunelveli 8.71 77.76,Tiruppur 11.11 77.34,Tiruvannamalai 12.23 79.07,Vellore 12.92 79.13",
  Telangana: "Adilabad 19.67 78.53,Hyderabad 17.39 78.49,Karimnagar 18.44 79.13,Khammam 17.25 80.15,Mahabubnagar 16.74 77.99,Nalgonda 17.05 79.27,Nizamabad 18.67 78.09,Ramagundam 18.76 79.47,Secunderabad 17.44 78.50,Warangal 17.97 79.59",
  Tripura: "Agartala 23.83 91.28",
  "Uttar Pradesh": "Agra 27.18 78.01,Aligarh 27.88 78.08,Amroha 28.90 78.47,Ayodhya 26.79 82.20,Azamgarh 26.07 83.18,Bahraich 27.57 81.59,Ballia 25.76 84.15,Banda 25.48 80.34,Barabanki 26.94 81.19,Bareilly 28.37 79.43,Basti 26.80 82.74,Bijnor 29.37 78.14,Budaun 28.04 79.13,Bulandshahr 28.41 77.85,Chandauli 25.26 83.27,Deoria 26.50 83.79,Etah 27.56 78.66,Etawah 26.78 79.02,Faizabad 26.77 82.14,Farrukhabad 27.39 79.58,Fatehpur 25.93 80.81,Firozabad 27.15 78.40,Ghaziabad 28.67 77.45,Ghazipur 25.58 83.58,Gonda 27.13 81.96,Gorakhpur 26.76 83.37,Greater Noida 28.47 77.50,Hapur 28.73 77.78,Hardoi 27.39 80.13,Hathras 27.60 78.05,Jaunpur 25.75 82.69,Jhansi 25.45 78.57,Kannauj 27.05 79.92,Kanpur 26.45 80.33,Lakhimpur Kheri 27.95 80.78,Lalitpur 24.69 78.41,Lucknow 26.85 80.95,Mainpuri 27.23 79.02,Mathura 27.49 77.67,Mau 25.94 83.56,Meerut 28.98 77.71,Mirzapur 25.15 82.57,Moradabad 28.84 78.77,Muzaffarnagar 29.47 77.70,Noida 28.57 77.33,Orai 25.99 79.45,Pilibhit 28.63 79.80,Pratapgarh 25.90 81.95,Prayagraj 25.44 81.85,Rae Bareli 26.23 81.24,Rampur 28.80 79.03,Saharanpur 29.97 77.55,Sambhal 28.59 78.57,Shahjahanpur 27.88 79.91,Sitapur 27.57 80.68,Sultanpur 26.26 82.07,Unnao 26.55 80.49,Varanasi 25.32 82.99,Vrindavan 27.58 77.70",
  Uttarakhand: "Almora 29.60 79.66,Dehradun 30.32 78.03,Haldwani 29.22 79.51,Haridwar 29.95 78.16,Kashipur 29.21 78.96,Nainital 29.38 79.46,Pithoragarh 29.58 80.22,Rishikesh 30.09 78.27,Roorkee 29.85 77.89,Rudrapur 28.98 79.40",
  "West Bengal": "Asansol 23.68 86.98,Balurghat 25.22 88.77,Bankura 23.23 87.07,Bardhaman 23.23 87.86,Berhampore 24.10 88.25,Cooch Behar 26.32 89.45,Darjeeling 27.04 88.26,Durgapur 23.52 87.31,Haldia 22.07 88.07,Howrah 22.59 88.31,Jalpaiguri 26.52 88.73,Kharagpur 22.35 87.23,Kolkata 22.57 88.36,Krishnanagar 23.40 88.50,Malda 25.01 88.14,Medinipur 22.42 87.32,Purulia 23.33 86.37,Siliguri 26.73 88.40",
};

export const CITIES: City[] = Object.entries(BY_STATE)
  .flatMap(([state, list]) =>
    list.split(",").map((c) => {
      const [, name, lat, lon] = c.match(/^(.+) ([\d.]+) ([\d.]+)$/)!;
      return { label: `${name}, ${state}`, lat: +lat, lon: +lon };
    }),
  )
  .sort((a, b) => a.label.localeCompare(b.label));

export const NEW_DELHI = CITIES.find((c) => c.label === "New Delhi, Delhi")!;
export const cityByLabel = (label: string) => CITIES.find((c) => c.label === label);
