from typing import Annotated, Literal

from pydantic import (
    AwareDatetime,
    BaseModel,
    ConfigDict,
    EmailStr,
    Field,
    StringConstraints,
)

Name = Annotated[
    str,
    StringConstraints(
        strip_whitespace=True, min_length=1, max_length=100, pattern=r"^[^\x00]+$"
    ),
]
Key = Annotated[str, StringConstraints(pattern=r"^[a-zA-Z0-9_-]{1,90}$")]
Amount = Annotated[int, Field(strict=True, gt=0, le=999999999999)]
Frequency = Literal["once", "weekly", "monthly", "quarterly", "yearly"]
Password = Annotated[str, Field(min_length=12, max_length=128)]


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Login(Input):
    email: EmailStr
    password: Password


class Register(Login):
    name: Name


class Change(Input):
    password: Password
    new_password: Password


class Refresh(Input):
    refresh: str | None = None


class PublicUser(BaseModel):
    id: str
    name: str
    email: str


class Tokens(BaseModel):
    demo: dict[str,str] | None = None
    access: str
    refresh: str | None
    user: PublicUser


class Account(Input):
    name: Name
    kind: Literal["bank", "cash"] = "bank"
    opening: int = Field(default=0, strict=True, ge=0, le=999999999999)


class Rename(Input):
    name: Name


class Entry(Input):
    account: Key
    amount: Amount
    kind: Literal["income", "expense", "transfer", "refund"]
    description: Name
    category: Name
    date: AwareDatetime
    merchant: str = Field(default="", max_length=80)
    destination: Key | None = None
    expense: Key | None = None


class NewEntry(Entry):
    id: Key | None = None
    status: Literal["posted", "pending", "failed"] = "posted"


class EditEntry(Entry):
    revision: int


class Budget(Input):
    name: Name = "Monthly budget"
    amount: Amount
    allocations: dict[Name, Amount] = Field(default_factory=dict, max_length=100)


class Bill(Input):
    name: Name
    amount: Amount
    frequency: Frequency = "once"
    due: AwareDatetime
    category: Name = "Utilities"


class Goal(Input):
    name: Name
    target: Amount
    deadline: AwareDatetime


class Contribution(Input):
    amount: Amount


class Policy(Input):
    provider: Name
    kind: Name
    number: Name
    premium: Amount
    coverage: Amount
    start: AwareDatetime
    renewal: AwareDatetime
    expiry: AwareDatetime
    frequency: Frequency = "yearly"


class Settlement(Input):
    account: Key
    id: Key


class Payment(Settlement):
    recipient: Name
    description: Name
    amount: Amount
    bill: (
        Annotated[str, StringConstraints(pattern=r"^[a-f0-9]{32}\+*$", max_length=2048)]
        | None
    ) = None


class NewPolicy(Policy):
    image: str | None = None
