from pydantic import BaseModel

class Account(BaseModel):
    id:int
    name:str
    handle:str

class Subscription(Account):
    favorite:bool

class Card(BaseModel):
    id:int
    owner:int
    caption:str
    tags:str
    topic:str|None
    published:int|None
    image:str

class Profile(Account):
    following:bool
    photos:list[Card]

class PrivateCard(Card):
    status:str
    revision:int
    eligible:int|None
    timing:str

class Detail(Card):
    liked:bool
    likes:int
    saved:bool
    comments:int
    pod:str|None

class Group(BaseModel):
    day:str
    topic:str
    title:str
    people:int
    count:int
    archived:bool
    photos:list[Card]

class Archive(BaseModel):
    photos:list[Card]
    pods:list[Group]

class Discovery(Archive):
    accounts:list[Account]

class Reply(BaseModel):
    id:int
    user_id:int
    photo_id:int
    body:str
    created:int

class Alert(BaseModel):
    id:int
    user_id:int
    photo_id:int
    seen:bool
    created:int

